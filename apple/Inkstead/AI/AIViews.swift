// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The AI panel, the consent sheet and the answer (AUD-16, AUD-17, AUD-20),
// built from the design system's Sheet, Banner, ListRow, SegmentedControl,
// Checkbox, Tag and Button.

/// Which engine answers, with the cloud icon for an external one.
struct AIEngineBadge: View {
    let engine: AIEngineInfo?
    let config: AIEngineConfig

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The Lumen look of AI (`LumenFlags.ai`, off by default): the AI mark in front, on the AI colour's container.
    private var lumen: Bool { LumenFlags.shared.ai }

    private var external: Bool { engine?.external ?? config.engine.isExternal }
    private var name: String {
        if let engine, !engine.name.isEmpty { return engine.name }
        if !config.name.isEmpty { return config.name }
        return config.engine.title
    }

    var body: some View {
        // One row, or the name over "Leaves this device" at the accessibility sizes, where the row cut the name off
        // (UI-21). The capsule becomes a rounded rectangle then (a radius past half the height draws a capsule).
        let large = typeSize.isAccessibilitySize
        let shape = RoundedRectangle(cornerRadius: large ? Tokens.Radius.m : 100, style: .continuous)
        (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s2))) {
            if lumen { LumenAIMark(compact: true) }
            Label {
                Text(verbatim: name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(wrappingAtLargeSizes: 1)
            } icon: {
                Image(systemName: external ? "cloud" : "iphone")
                    .foregroundStyle(external ? colors.accent : colors.onSurfaceMuted)
            }
            .labelStyle(.titleAndIcon)
            if external {
                Text(ai: "Leaves this device")
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .padding(.vertical, large ? Tokens.Spacing.s2 : 0)
        .frame(minHeight: 28)
        .background(shape.fill(lumen ? colors.aiContainer : colors.surfaceRaised))
        .overlay { if !lumen { shape.strokeBorder(colors.outline) } }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ai.engine")
    }
}

/// A banner (design system): warning, danger or plain.
struct AIBanner: View {
    enum Tone { case info, warning, danger }

    let tone: Tone
    let text: String
    var actionTitle: String?
    var action: (() -> Void)?

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
            Image(systemName: tone == .danger ? "exclamationmark.triangle" : "info.circle")
                .foregroundStyle(tone == .danger ? colors.danger : (tone == .warning ? colors.warning : colors.onSurfaceMuted))
            Text(verbatim: text)
                .font(.subheadline)
                .foregroundStyle(colors.onSurface)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let actionTitle, let action {
                InkTapArea(action: action) {
                    Text(verbatim: actionTitle).font(.subheadline.weight(.semibold)).underline()
                }
                .foregroundStyle(colors.onSurface)
            }
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s3)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                .fill(tone == .danger ? colors.dangerContainer : (tone == .warning ? colors.warningContainer : colors.surfaceSunken))
        )
    }
}

enum AINoticeText {
    static func text(_ notice: AINotice, summary: Bool, hidePrivateCount: Bool = false) -> String {
        switch notice {
        case .shortText: AIL10n.tr("This note is short, so a summary adds little.")
        case .keywordsOnly: AIL10n.tr("Search by meaning is not ready yet, so this uses keywords only.")
        case .excluded(let n):
            hidePrivateCount ? LumenAIStrings.tr("Private sources were left out.")
                : AIL10n.format("%lld private items stay on this device and are left out.", Int(n))
        case .inParts(let n):
            summary ? AIL10n.format("The text is long, so it is summarized in %lld parts first.", Int(n)) : ""
        // Said by the "Ask" card on a selection (Phase 4).
        case .textOnly: ""
        }
    }
}

/// The answer: one row per line, source numbers as small buttons, the
/// cited passages as cards under it.
struct AIAnswerView: View {
    let outcome: AIOutcome
    let onOpen: (AIPassage) -> Void

    @Environment(\.inkColors) private var colors

    @ScaledMetric(relativeTo: .caption2) private var referenceWidth: CGFloat = 44
    private var rtl: Bool { outcome.text.isMostlyRightToLeft }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            ForEach(outcome.parts) { part in
                partRow(part)
            }
            if outcome.finish == .interrupted {
                Text(ai: "Interrupted").font(.caption).foregroundStyle(colors.warning)
            } else if outcome.finish == .stopped {
                Text(ai: "Stopped").font(.caption).foregroundStyle(colors.onSurfaceMuted)
            }
            if outcome.noSource {
                AIBanner(tone: .warning, text: AIL10n.tr("This answer cites nothing from your notes. Check it before you rely on it."))
            }
            if !outcome.sources.isEmpty {
                Text(ai: "Sources")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(.top, Tokens.Spacing.s2)
                ForEach(outcome.sources) { source in
                    AISourceCard(passage: source) { onOpen(source) }
                }
            }
        }
        .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func partRow(_ part: AIPart) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s2) {
            switch part.style {
            case .bullet:
                Text(verbatim: "•").foregroundStyle(colors.onSurfaceMuted)
            case .task:
                Image(systemName: "square").font(.footnote).foregroundStyle(colors.onSurfaceMuted)
            case .heading, .paragraph:
                EmptyView()
            }
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                Text(verbatim: part.text)
                    .font(part.style == .heading ? .headline : .body)
                    .foregroundStyle(colors.onSurface)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                if !part.refs.isEmpty, AIRefs.show {
                    if LumenFlags.shared.ai {
                        let width = max(44, referenceWidth)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: width, maximum: width), spacing: 4)],
                                  alignment: .leading, spacing: 4) {
                            references(part, lumen: true)
                        }
                    } else {
                        HStack(spacing: Tokens.Spacing.s1) { references(part, lumen: false) }
                    }
                }
            }
        }
    }

    private func references(_ part: AIPart, lumen: Bool) -> some View {
        ForEach(part.refs, id: \.self) { n in
            if !lumen || outcome.source(n) != nil {
                InkTapArea {
                    if let source = outcome.source(n) { onOpen(source) }
                } label: {
                    Text(verbatim: AIRefs.number(n))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(colors.onAccentContainer)
                        .padding(.horizontal, 6)
                        .frame(minWidth: 20, minHeight: 20)
                        .background(Capsule().fill(colors.accentContainer))
                        .frame(minWidth: lumen ? 44 : nil, minHeight: lumen ? 44 : nil)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(verbatim: AIL10n.format("Source %lld", Int(n))))
            }
        }
    }
}

enum AIRefs {
    /// "Show source references".
    static var show = true

    /// The number in the app's digits (Q-UI-3).
    static func number(_ n: UInt32) -> String {
        let formatter = NumberFormatter()
        formatter.locale = AppSettings.shared.locale
        return formatter.string(from: NSNumber(value: n)) ?? String(n)
    }
}

/// A cited passage: where it is and its first words. Tapping opens the spot.
struct AISourceCard: View {
    let passage: AIPassage
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    /// The number's circle grows with its text (UI-21); 24 at the default size.
    @ScaledMetric(relativeTo: .caption) private var badge: CGFloat = 24

    var body: some View {
        InkTapArea(action: action) {
            HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                Text(verbatim: AIRefs.number(passage.n))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(LumenFlags.shared.ai ? colors.ai : colors.onAccentContainer)
                    .frame(minWidth: badge, minHeight: badge)
                    .background(Circle().fill(LumenFlags.shared.ai ? colors.aiContainer : colors.accentContainer))
                VStack(alignment: .leading, spacing: 2) {
                    Label {
                        Text(verbatim: passage.displayLabel).font(.subheadline.weight(.semibold)).lineLimit(wrappingAtLargeSizes: 1)
                    } icon: {
                        Image(systemName: passage.symbol)
                    }
                    .foregroundStyle(colors.onSurface)
                    Text(verbatim: passage.text)
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(Tokens.Spacing.s3)
            // Lumen: the source as a card in 16 pt corners.
            .background(RoundedRectangle(cornerRadius: LumenFlags.shared.ai ? 16 : Tokens.Radius.m, style: .continuous).fill(colors.surfaceRaised))
            .overlay(RoundedRectangle(cornerRadius: LumenFlags.shared.ai ? 16 : Tokens.Radius.m, style: .continuous).strokeBorder(colors.outline))
            .contentShape(Rectangle())
        }
        .accessibilityHint(Text(ai: "Opens the spot in your notes"))
    }
}

// MARK: - Consent sheet

/// What will be sent, before anything leaves the device (AUD-20 step 2):
/// the connection, the text with its token count, and Send, Do it
/// locally and Cancel.
struct AIConsentSheet: View {
    let plan: AIPlanBackend
    let localAvailable: Bool
    let onSend: () -> Void
    let onLocal: () -> Void
    let onCancel: () -> Void

    @State private var included: [String: Bool] = [:]
    @State private var showsText = false
    @State private var tokens: UInt32 = 0
    @Environment(\.inkColors) private var colors

    /// The Lumen look (`LumenFlags.ai`): the look only. The words, their order, the choices and their order, what is
    /// on by default and what is sent stay as they are; Cancel is as wide as Send.
    private var lumen: Bool { LumenFlags.shared.ai }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    Text(ai: "This text will be sent to your engine. Nothing leaves the device unless you choose Send.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                    connection
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                        Text(verbatim: AIL10n.format("About %lld tokens", Int(tokens)))
                            .font(.headline)
                            .accessibilityIdentifier("ai.consent.tokens")
                        Text(ai: "Your provider may charge for these tokens.")
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    if lumen {
                        if !plan.excluded.isEmpty {
                            AIBanner(tone: .info, text: LumenAIStrings.tr("Private sources were left out."))
                        }
                    } else {
                        ForEach(plan.excluded, id: \.path) { item in
                            AIBanner(tone: .info, text: AIL10n.format("%@ stays on this device.", LibraryPath.stem(item.path)))
                        }
                    }
                    if plan.passages.count > 1 {
                        if lumen {
                            LumenAISectionTitle(text: Text(ai: "Passages"))
                        } else {
                            Text(ai: "Passages")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                        let rows = VStack(spacing: 0) {
                            ForEach(plan.passages) { passage in
                                passageRow(passage)
                                if passage.id != plan.passages.last?.id { Divider().padding(.leading, 48) }
                            }
                        }
                        if lumen {
                            rows.lumenCard(radius: 22, padding: 0)
                        } else {
                            rows.background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
                        }
                    }
                    DisclosureGroup(isExpanded: $showsText) {
                        Text(verbatim: plan.preview)
                            .font(.system(.footnote, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(Tokens.Spacing.s3)
                            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceSunken))
                    } label: {
                        Text(ai: "Show the text")
                    }
                    .accessibilityIdentifier("ai.consent.preview")
                    if !localAvailable {
                        Text(ai: "No local model on this device yet, so this can't run locally.")
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                }
                .padding(Tokens.Spacing.s6)
            }
            .background(lumen ? colors.surfaceGrouped : colors.surface)
            .navigationTitle(Text(ai: "Send to your engine?"))
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) { actions }
        }
        .onAppear {
            tokens = plan.tokensToSend
            for p in plan.passages { included[p.id] = p.included }
        }
        .interactiveDismissDisabled()
    }

    private var connection: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            if lumen {
                LumenSettingsTile("cloud", hue: .blue)
            } else {
                Image(systemName: "cloud")
                    .font(.title3)
                    .foregroundStyle(colors.accent)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: plan.engine.name).font(.body.weight(.semibold))
                Text(verbatim: plan.engine.baseURL)
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(Tokens.Spacing.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(LumenAIConsentCard(lumen: lumen))
        .accessibilityElement(children: .combine)
    }

    private func passageRow(_ passage: AIPassage) -> some View {
        let on = included[passage.id] ?? true
        return InkTapArea {
            plan.setIncluded(passage.id, !on)
            included[passage.id] = !on
            tokens = plan.tokensToSend
        } label: {
            HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                Image(systemName: on ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundStyle(on ? colors.accent : colors.outlineStrong)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: passage.displayLabel).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(verbatim: passage.text).font(.footnote).foregroundStyle(colors.onSurfaceMuted).lineLimit(2)
                }
                Spacer(minLength: 0)
                Text(verbatim: AIL10n.format("%lld tokens", Int(passage.tokens)))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .padding(Tokens.Spacing.s3)
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var actions: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            // Lumen: Cancel as wide as Send, so saying no is as easy to find as saying yes. The same choices in the
            // same order.
            InkButton(variant: .secondary, role: .cancel, action: onCancel) { Text(ai: "Cancel").frame(maxWidth: lumen ? .infinity : nil) }
                .accessibilityIdentifier("ai.consent.cancel")
            if !lumen { Spacer() }
            // R12 (2026-11-26): hidden until the core can run one request on this device in place of the chosen
            // engine; until then this button only cancelled.
            if LocalOverride.isSupported {
                InkButton(variant: .secondary, action: onLocal) { Text(ai: "Do it locally").frame(maxWidth: lumen ? .infinity : nil) }
                    .disabled(!localAvailable)
                    .accessibilityIdentifier("ai.consent.local")
            }
            InkButton(variant: .primary, action: onSend) { Text(ai: "Send").frame(maxWidth: lumen ? .infinity : nil) }
                .disabled(included.values.allSatisfy { !$0 } && !included.isEmpty)
                .accessibilityIdentifier("ai.consent.send")
        }
        .controlSize(.large)
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.vertical, Tokens.Spacing.s3)
        .background(lumen ? colors.surfaceGrouped : colors.surface)
    }
}

/// The consent sheet's engine card: Lumen's card, or the raised fill as before.
private struct LumenAIConsentCard: ViewModifier {
    let lumen: Bool

    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        if lumen {
            content.lumenCard(radius: 22, padding: 0)
        } else {
            content.background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
        }
    }
}

// MARK: - Summary panel

/// "Summarize" (AUD-16): the engine, the format, the streamed summary with
/// its sources, and Insert.
struct AISummarySheet: View {
    @Bindable var model: AISummaryModel
    /// Inserts the Markdown into the note open in the editor; `nil` when the
    /// source is not a Markdown note open here.
    var insertInEditor: ((String) -> Void)?
    let onOpen: (AIPassage) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var toast: String?
    @State private var openSettings = false

    /// The Lumen look (`LumenFlags.ai`): the grouped background, the summary on its card with the AI mark.
    private var lumen: Bool { LumenFlags.shared.ai }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    AIEngineBadge(engine: model.engine, config: model.engineConfig)
                    InkSegmentedControl(Text(ai: "Format"), selection: $model.format,
                        segments: AISummaryFormat.allCases.map { InkSegment($0, Text(verbatim: $0.title)) })
                    .disabled(model.stage == .running || model.stage == .preparing)
                    .accessibilityIdentifier("ai.summary.format")
                    ForEach(model.notices, id: \.self) { notice in
                        let text = AINoticeText.text(notice, summary: true, hidePrivateCount: lumen)
                        if !text.isEmpty { AIBanner(tone: .info, text: text) }
                    }
                    content
                    if let toast {
                        AIBanner(tone: .info, text: toast)
                    }
                }
                .padding(Tokens.Spacing.s6)
            }
            .background(lumen ? colors.surfaceGrouped : colors.surface)
            .navigationTitle(Text(ai: "Summary"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton { model.stop(); dismiss() } label: { Text(ai: "Close") }
                }
            }
            .safeAreaInset(edge: .bottom) { actions }
        }
        .sheet(isPresented: Binding(get: { model.isConsentShown }, set: { if !$0 && model.isConsentShown { model.decline() } })) {
            if let plan = model.plan {
                AIConsentSheet(
                    plan: plan, localAvailable: model.service.localAvailable,
                    onSend: { Task { await model.send() } },
                    onLocal: { model.decline() },
                    onCancel: { model.decline() }
                )
                .inkThemed()
            }
        }
        .sheet(isPresented: $openSettings) {
            NavigationStack { AISettingsView() }.inkThemed()
        }
        .onChange(of: model.format) { _, _ in
            if model.stage == .done || model.stage == .idle { Task { await model.start() } }
        }
        .task {
            AIRefs.show = model.service.settings.showSourceRefs
            AIBackgroundWatcher.watch(model.service)
            if model.engineConfig.engine != .off, model.stage == .idle { await model.start() }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.stage {
        case .idle:
            if model.engineConfig.engine == .off {
                AIBanner(
                    tone: .info, text: AIL10n.offText(model.service),
                    actionTitle: AIL10n.tr("Open settings"), action: { openSettings = true }
                )
            } else {
                Text(ai: "Nothing was sent.").font(.subheadline).foregroundStyle(colors.onSurfaceMuted)
            }
        case .preparing:
            HStack(spacing: Tokens.Spacing.s3) {
                ProgressView()
                Text(ai: "Gathering the text")
            }
        case .consent:
            Text(ai: "Waiting for your answer").font(.subheadline).foregroundStyle(colors.onSurfaceMuted)
        case .running:
            VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                HStack(spacing: Tokens.Spacing.s3) {
                    ProgressView()
                    if model.partsTotal > 0, model.partsDone < model.partsTotal {
                        Text(verbatim: AIL10n.format("Part %lld of %lld", Int(model.partsDone) + 1, Int(model.partsTotal)))
                    } else {
                        Text(ai: "Writing the summary")
                    }
                }
                if !model.streamed.isEmpty {
                    let streamed = Text(verbatim: model.streamed)
                        .font(.body)
                        .foregroundStyle(colors.onSurface)
                        .frame(maxWidth: .infinity, alignment: model.streamed.isMostlyRightToLeft ? .trailing : .leading)
                        .multilineTextAlignment(model.streamed.isMostlyRightToLeft ? .trailing : .leading)
                    if lumen {
                        LumenAIMadeCard { streamed }
                    } else {
                        streamed
                    }
                }
            }
        case .done:
            if let outcome = model.outcome {
                if outcome.notFound || outcome.parts.isEmpty {
                    Text(ai: model.format == .actionItems ? "No action items found." : "No summary came back.")
                        .foregroundStyle(colors.onSurfaceMuted)
                } else if lumen {
                    // Lumen: the summary on its card, marked as made by AI.
                    LumenAIMadeCard { AIAnswerView(outcome: outcome, onOpen: onOpen) }
                } else {
                    AIAnswerView(outcome: outcome, onOpen: onOpen)
                }
            }
        case .failed(let message):
            AIBanner(
                tone: .danger, text: message,
                actionTitle: AIL10n.tr("Try again"), action: { Task { await model.start() } }
            )
            // R12: hidden until the core supports the local override; until then it ran the same engine again.
            if LocalOverride.isSupported, model.failedExternally, model.service.localAvailable {
                InkButton(variant: .quiet) { Task { await model.start() } } label: { Text(ai: "Try locally?") }
            }
        }
    }

    @ViewBuilder
    private var actions: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            if model.stage == .running {
                InkButton(variant: .secondary, action: model.stop) { Label { Text(ai: "Stop") } icon: { Image(systemName: "stop.fill") } }
                    .accessibilityIdentifier("ai.stop")
            }
            if model.stage == .done, let outcome = model.outcome, !outcome.parts.isEmpty {
                InkButton(variant: .secondary) {
                    UIPasteboard.general.string = outcome.text
                    toast = AIL10n.tr("Copied")
                } label: {
                    Text(ai: "Copy")
                }
                Spacer()
                InkButton(variant: .secondary) {
                    insertAsNote()
                } label: {
                    Text(ai: "Insert as new note")
                }
                if model.isMarkdownNote {
                    InkButton(variant: .primary) {
                        insert()
                    } label: {
                        Text(ai: "Insert")
                    }
                    .accessibilityIdentifier("ai.summary.insert")
                }
            } else if model.stage == .idle || model.stage == .done {
                Spacer()
                InkButton(variant: .primary) {
                    Task { await model.start() }
                } label: {
                    Text(ai: "Summarize")
                }
                .disabled(model.engineConfig.engine == .off)
                .accessibilityIdentifier("ai.summarize")
            }
        }
        .controlSize(.large)
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.vertical, Tokens.Spacing.s3)
        .background(lumen ? colors.surfaceGrouped : colors.surface)
    }

    private func insert() {
        let title = AIL10n.tr("Summary")
        if let insertInEditor {
            guard let markdown = model.markdown(title: title) else { return }
            insertInEditor(markdown)
            dismiss()
            return
        }
        do {
            try model.insert(title: title)
            dismiss()
        } catch {
            toast = AIWork.message(error)
        }
    }

    private func insertAsNote() {
        let title = AIL10n.format("Summary of %@", LibraryPath.stem(model.path))
        do {
            let path = try model.insertAsNote(title: title)
            toast = AIL10n.format("Saved as %@", LibraryPath.stem(path))
        } catch {
            toast = AIWork.message(error)
        }
    }
}

// MARK: - Ask

/// "Ask" (AUD-17): questions about this note, this folder or everything,
/// with source cards under each answer.
struct AIAskSheet: View {
    static func examples(language: String) -> [String] {
        switch language {
        case "nl": ["Wat zijn de belangrijkste punten?", "Welke deadlines staan er in mijn notities?", "Welke vragen moet ik nog beantwoorden?"]
        case "ar": ["ما أهم النقاط؟", "ما المواعيد النهائية المذكورة في ملاحظاتي؟", "ما الأسئلة التي لم أجب عنها بعد؟"]
        default: ["What are the main points?", "Which deadlines are in my notes?", "What questions do I still need to answer?"]
        }
    }

    private var lumen: Bool { LumenFlags.shared.ai }
    @Bindable var model: AIAskModel
    let onOpen: (AIPassage) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var openSettings = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !lumen {
                    InkSegmentedControl(Text(ai: "Scope"), selection: $model.scope,
                        segments: model.scopes.map { InkSegment($0, Text(verbatim: $0.title)) })
                    .padding(.horizontal, Tokens.Spacing.s4)
                    .padding(.vertical, Tokens.Spacing.s2)
                    .accessibilityIdentifier("ai.ask.scope")
                    Divider()
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                            if !lumen { AIEngineBadge(engine: nil, config: model.engineConfig) }
                            if model.engineConfig.engine == .off {
                                AIBanner(
                                    tone: .info, text: AIL10n.offText(model.service),
                                    actionTitle: AIL10n.tr("Open settings"), action: { openSettings = true }
                                )
                            } else if model.entries.isEmpty {
                                if lumen {
                                    VStack(spacing: 10) {
                                        Image(systemName: "questionmark.bubble").font(.title2).foregroundStyle(colors.ai)
                                            .frame(width: 56, height: 56)
                                            .background(colors.aiContainer, in: RoundedRectangle(cornerRadius: 18))
                                            .accessibilityHidden(true)
                                        Text(verbatim: LumenAIStrings.tr("Ask about your notes")).font(.title3.bold())
                                            .accessibilityAddTraits(.isHeader)
                                        Text(verbatim: LumenAIStrings.tr("Answers from your notes, with sources"))
                                            .foregroundStyle(colors.onSurfaceMuted)
                                    }
                                    .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 32)
                                    if model.question.isEmpty { suggestions }
                                } else {
                                    Text(ai: "Ask about your notes. Answers come only from your notes and show where they come from.")
                                        .font(.subheadline)
                                        .foregroundStyle(colors.onSurfaceMuted)
                                }
                            }
                            ForEach(model.notices, id: \.self) { notice in
                                let text = AINoticeText.text(notice, summary: false, hidePrivateCount: lumen)
                                if !text.isEmpty { AIBanner(tone: .info, text: text) }
                            }
                            ForEach(model.entries) { entry in
                                entryView(entry).id(entry.id)
                            }
                            if let saved = model.savedPath {
                                AIBanner(tone: .info, text: AIL10n.format("Saved as %@", LibraryPath.stem(saved)))
                            }
                        }
                        .padding(Tokens.Spacing.s4)
                    }
                    .onChange(of: model.entries.count) { _, _ in
                        if let last = model.entries.last { withAnimation(InkMotion.movement(Tokens.Motion.scroll)) { proxy.scrollTo(last.id, anchor: .bottom) } }
                    }
                }
                Divider()
                inputBar
                if lumen { contextBar }
            }
            .background(colors.surface)
            .navigationTitle(Text(ai: "Ask"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton { model.stop(); dismiss() } label: { Text(ai: "Close") }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if lumen {
                        InkBarButton { model.newChat() } label: { Image(systemName: "square.and.pencil") }
                            .accessibilityLabel(Text(ai: "New chat"))
                            .accessibilityIdentifier("ai.ask.new")
                            .disabled(model.busy || model.entries.isEmpty)
                        InkBarButton { model.save() } label: { Image(systemName: "square.and.arrow.down") }
                            .accessibilityLabel(Text(ai: "Save as note"))
                            .accessibilityIdentifier("ai.ask.save")
                            .disabled(model.busy || model.entries.isEmpty)
                    } else {
                        InkMenuButton {
                            InkMenuItemButton { model.newChat() } label: { Label { Text(ai: "New chat") } icon: { Image(systemName: "square.and.pencil") } }
                            InkMenuItemButton { model.save() } label: { Label { Text(ai: "Save as note") } icon: { Image(systemName: "square.and.arrow.down") } }
                                .disabled(model.entries.isEmpty)
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .accessibilityLabel(Text(ai: "More"))
                    }
                }
            }
        }
        .sheet(isPresented: Binding(get: { model.consentPlan != nil }, set: { if !$0, model.consentPlan != nil { model.decline() } })) {
            if let plan = model.consentPlan {
                AIConsentSheet(
                    plan: plan, localAvailable: model.service.localAvailable,
                    onSend: { Task { await model.approve() } },
                    onLocal: { model.decline() },
                    onCancel: { model.decline() }
                )
                .inkThemed()
            }
        }
        .sheet(isPresented: $openSettings) {
            NavigationStack { AISettingsView() }.inkThemed()
        }
        .inkAlert(
            Text(ai: "Something went wrong"),
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } }),
            message: Text(verbatim: model.errorMessage ?? ""),
            actions: [InkAlertAction(Text(ai: "OK"), role: .cancel)]
        )
        .task {
            AIRefs.show = model.service.settings.showSourceRefs
            AIBackgroundWatcher.watch(model.service)
        }
    }

    private func entryView(_ entry: AIAskModel.Entry) -> some View {
        AIAskEntryView(question: entry.question, external: entry.external, failure: entry.failure,
                       outcome: entry.outcome, running: entry.running, streamed: entry.streamed, onOpen: onOpen)
    }

    private var suggestions: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            ForEach(Array(Self.examples(language: AppSettings.shared.languageCode).enumerated()), id: \.offset) { index, example in
                InkTapArea { model.question = example } label: {
                    Text(verbatim: example)
                        .font(.subheadline)
                        .foregroundStyle(colors.accent)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, Tokens.Spacing.s3)
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .background(colors.tintSoft, in: RoundedRectangle(cornerRadius: Tokens.Radius.m))
                }
                .accessibilityIdentifier("ai.ask.example.\(index)")
            }
        }
    }

    private var contextBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack { contextControls }
            VStack(alignment: .leading) { contextControls }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.bottom, Tokens.Spacing.s2)
    }

    @ViewBuilder private var contextControls: some View {
        if model.scopes.count == 1 {
            Label(model.scope.title, systemImage: "doc.on.doc").font(.subheadline)
                .accessibilityIdentifier("ai.ask.scope")
        } else {
            InkPicker(selection: $model.scope) {
                ForEach(model.scopes, id: \.self) { scope in Text(verbatim: scope.title).tag(scope) }
            } label: { Text(ai: "Scope") }
            .accessibilityIdentifier("ai.ask.scope")
            .disabled(model.busy)
        }
        AIEngineBadge(engine: nil, config: model.engineConfig)
    }

    private var inputBar: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            // The Composer element: Send shows (dimmed) until there is a question; no microphone here.
            InkComposer(
                Text(ai: "Ask a question"),
                text: $model.question,
                sendLabel: Text(ai: "Ask"),
                dictateLabel: Text(ai: "Ask"),
                onSend: { Task { await model.ask() } }
            )
            .disabled(model.busy || model.engineConfig.engine == .off)
            .accessibilityIdentifier("ai.ask.field")
            if model.busy {
                InkIconButton(Text(ai: "Stop"), systemImage: "stop.fill", action: model.stop)
            }
        }
        .padding(Tokens.Spacing.s3)
        .background(colors.surface)
    }
}

/// One question and its answer in Ask: the question on the right, then the answer with where it was made (this
/// device or the external engine), "Not in your notes", the failure, or the answer as it comes in.
struct AIAskEntryView: View {
    let question: String
    let external: Bool
    let failure: String?
    let outcome: AIOutcome?
    let running: Bool
    let streamed: String
    let onOpen: (AIPassage) -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack {
                Spacer(minLength: Tokens.Spacing.s8)
                Text(verbatim: question)
                    .padding(.horizontal, Tokens.Spacing.s4)
                    .padding(.vertical, Tokens.Spacing.s3)
                    .foregroundStyle(colors.onAccentContainer)
                    .background(RoundedRectangle(cornerRadius: LumenFlags.shared.ai ? 20 : Tokens.Radius.l, style: .continuous)
                        .fill(colors.accentContainer))
            }
            HStack(alignment: .top, spacing: Tokens.Spacing.s2) {
                Image(systemName: external ? "cloud" : "iphone")
                    .foregroundStyle(external ? colors.accent : colors.onSurfaceMuted)
                    .accessibilityLabel(Text(ai: external ? "Answered by your external engine" : "Answered on this device"))
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    // Lumen: every answer says it is made by AI.
                    if LumenFlags.shared.ai, failure == nil { LumenAIMark() }
                    if let failure {
                        AIBanner(tone: .danger, text: failure)
                    } else if let outcome {
                        if outcome.notFound {
                            Text(ai: "Not in your notes.").foregroundStyle(colors.onSurfaceMuted)
                        } else {
                            AIAnswerView(outcome: outcome, onOpen: onOpen)
                        }
                    } else if running {
                        if streamed.isEmpty {
                            ProgressView()
                        } else {
                            Text(verbatim: streamed).foregroundStyle(colors.onSurface)
                        }
                    }
                }
            }
        }
    }
}

/// Opens the spot a source points to: the line of a note, the page of a
/// notebook or PDF, the notebook of a recording.
@MainActor
enum AISourceOpener {
    static func open(_ passage: AIPassage, store: LibraryStore) {
        let path = passage.path
        switch passage.anchor.kind {
        case .line, .selection:
            store.open(path: path, line: passage.anchor.kind == .line ? Int(passage.anchor.line) : nil)
        case .page:
            store.open(path: path, pageID: passage.anchor.pageID)
        case .docPage:
            store.open(path: path, pageID: String(passage.anchor.page))
        case .time:
            let recording = passage.anchor.recording ?? path
            if let range = recording.range(of: ".ink/") {
                store.open(path: String(recording[..<range.lowerBound]) + ".ink")
            } else {
                store.open(path: path)
            }
        }
    }
}

/// Shows the sheet an editor asked for.
struct AISheetHost: View {
    let sheet: AISheet
    var insertInEditor: ((String) -> Void)?
    let onOpen: (AIPassage) -> Void

    var body: some View {
        switch sheet {
        case .summary(let model):
            AISummarySheet(model: model, insertInEditor: insertInEditor, onOpen: onOpen)
        case .ask(let model):
            AIAskSheet(model: model, onOpen: onOpen)
        }
    }
}

extension AIService {
    /// Whether any AI feature has an engine ("Off" hides them all).
    var isOn: Bool {
        engineConfig(.summarize).engine != .off || engineConfig(.ask).engine != .off
    }
}

/// What an editor opens: the summary panel or the chat.
enum AISheet: Identifiable {
    case summary(AISummaryModel)
    case ask(AIAskModel)

    var id: ObjectIdentifier {
        switch self {
        case .summary(let m): ObjectIdentifier(m)
        case .ask(let m): ObjectIdentifier(m)
        }
    }
}

/// Whether the core can run one AI request on this device in place of the chosen engine (R12). Not yet: "Do it
/// locally" and "Try locally?" stay hidden until it can.
enum LocalOverride {
    static let isSupported = false
}
