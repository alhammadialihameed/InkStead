// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Group 6 Notes and reading, the first six: Editor blocks, Format bar, Link suggestions, Backlinks, Note info and
// Local graph (design/elements/*.json). The typed note itself is the app's TextKit 2 editor; these are the pieces it
// draws over and around the text, from the element tokens.

// MARK: Editor blocks

/// A callout's kind: each has its icon and its name, so color is never alone.
public enum InkCalloutKind: String, CaseIterable, Sendable {
    case note, tip, warning, danger

    public var systemImage: String {
        switch self {
        case .note: "info.circle"
        case .tip: "lightbulb"
        case .warning: "exclamationmark.triangle"
        case .danger: "exclamationmark.octagon"
        }
    }

    static func look(_ kind: InkCalloutKind, _ c: Tokens.Color) -> (fill: Color, icon: Color) {
        switch kind {
        case .note: (EditorBlocksTokens.noteFill(c), EditorBlocksTokens.noteIcon(c))
        case .tip: (EditorBlocksTokens.tipFill(c), EditorBlocksTokens.tipIcon(c))
        case .warning: (EditorBlocksTokens.warningFill(c), EditorBlocksTokens.warningIcon(c))
        case .danger: (EditorBlocksTokens.dangerFill(c), EditorBlocksTokens.dangerIcon(c))
        }
    }
}

/// A callout ([!tip]): its icon and name, then its words; a foldable one opens from its title.
/// VoiceOver: "Tip. Measure each length three times."
public struct InkCallout: View {
    private let kind: InkCalloutKind
    private let title: Text
    private let content: Text
    @Binding private var open: Bool
    private let foldable: Bool

    @Environment(\.inkColors) private var colors

    public init(_ kind: InkCalloutKind, title: Text, content: Text, open: Binding<Bool> = .constant(true), foldable: Bool = false) {
        self.kind = kind
        self.title = title
        self.content = content
        _open = open
        self.foldable = foldable
    }

    public var body: some View {
        let look = InkCalloutKind.look(kind, colors)
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
            Button { if foldable { open.toggle() } } label: {
                HStack(spacing: Tokens.Spacing.s2) {
                    Image(systemName: kind.systemImage).foregroundStyle(look.icon).accessibilityHidden(true)
                    title.font(.subheadline.weight(.semibold)).foregroundStyle(EditorBlocksTokens.calloutText(colors))
                    Spacer(minLength: 0)
                    if foldable {
                        Image(systemName: "chevron.down").rotationEffect(.degrees(open ? 0 : -90))
                            .foregroundStyle(look.icon).accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!foldable)
            .accessibilityAddTraits(foldable ? .isButton : [])
            .accessibilityValue(foldable ? (open ? Text("Expanded") : Text("Collapsed")) : Text(verbatim: ""))
            if open {
                content.font(.body).foregroundStyle(EditorBlocksTokens.calloutText(colors)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(Tokens.Spacing.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(look.fill))
        .accessibilityElement(children: .combine)
    }
}

/// A quote: a bar at the leading edge and the words in the muted color.
public struct InkQuoteBlock: View {
    private let content: Text

    @Environment(\.inkColors) private var colors

    public init(_ content: Text) {
        self.content = content
    }

    public var body: some View {
        HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
            Rectangle().fill(EditorBlocksTokens.quoteBar(colors)).frame(width: 3).accessibilityHidden(true)
            content.font(.body).foregroundStyle(EditorBlocksTokens.quoteText(colors)).fixedSize(horizontal: false, vertical: true)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A task: a box that ticks; a done task is drawn through. VoiceOver: "Plot T² against L, task, not done, button".
public struct InkTaskBlock: View {
    private let content: Text
    @Binding private var done: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(_ content: Text, done: Binding<Bool>) {
        self.content = content
        _done = done
    }

    static func look(done: Bool, enabled: Bool, _ c: Tokens.Color) -> (box: Color, fill: Color?, check: Color) {
        if !enabled { return (EditorBlocksTokens.disabled(c), done ? EditorBlocksTokens.disabled(c) : nil, EditorBlocksTokens.checkDisabled(c)) }
        return done ? (EditorBlocksTokens.boxOn(c), EditorBlocksTokens.boxOn(c), EditorBlocksTokens.check(c)) : (EditorBlocksTokens.box(c), nil, EditorBlocksTokens.check(c))
    }

    public var body: some View {
        let look = Self.look(done: done, enabled: isEnabled, colors)
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        Button { done.toggle() } label: {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
                ZStack {
                    if let fill = look.fill { shape.fill(fill) }
                    shape.strokeBorder(look.box, lineWidth: 1.5)
                    if done { Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(look.check) }
                }
                .frame(width: 20, height: 20)
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
                content.font(.body)
                    .strikethrough(done, color: EditorBlocksTokens.doneText(colors))
                    .foregroundStyle(done ? EditorBlocksTokens.doneText(colors) : EditorBlocksTokens.body(colors))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .frame(minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(done ? [.isToggle, .isSelected] : .isToggle)
    }
}

/// Code with its language, line numbers and Copy; long lines scroll inside the block.
public struct InkCodeBlock: View {
    private let language: String
    private let lines: [String]
    private let copyLabel: Text
    private let onCopy: () -> Void

    @Environment(\.inkColors) private var colors

    public init(language: String, code: String, copyLabel: Text, onCopy: @escaping () -> Void) {
        self.language = language
        lines = code.components(separatedBy: "\n")
        self.copyLabel = copyLabel
        self.onCopy = onCopy
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
            HStack {
                Text(verbatim: language).font(.caption.monospaced()).foregroundStyle(EditorBlocksTokens.codeMeta(colors))
                Spacer()
                Button(action: onCopy) { Label { copyLabel } icon: { Image(systemName: "doc.on.doc") } }
                    .buttonStyle(InkTokenButtonStyle(fill: nil, label: EditorBlocksTokens.copy(colors), disabledFill: nil,
                                                     disabledLabel: EditorBlocksTokens.disabled(colors), focus: EditorBlocksTokens.focus(colors)))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
                            Text(verbatim: "\(index + 1)").foregroundStyle(EditorBlocksTokens.codeMeta(colors)).frame(minWidth: 18, alignment: .trailing)
                                .accessibilityHidden(true)
                            Text(verbatim: line).foregroundStyle(EditorBlocksTokens.code(colors)).fixedSize()
                        }
                    }
                }
                .font(.callout.monospaced())
            }
        }
        .padding(Tokens.Spacing.s3)
        .background(shape.fill(EditorBlocksTokens.codeFill(colors)))
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// An embed (![[ ]]): the thing itself in a box with its title and one action, or why it can't show.
public struct InkEmbedBlock<Content: View>: View {
    private let title: Text
    private let actionLabel: Text?
    private let action: (() -> Void)?
    private let content: Content

    @Environment(\.inkColors) private var colors

    public init(_ title: Text, actionLabel: Text? = nil, action: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.actionLabel = actionLabel
        self.action = action
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack {
                title.font(.subheadline.weight(.semibold)).foregroundStyle(EditorBlocksTokens.embedTitle(colors))
                Spacer()
                if let actionLabel, let action {
                    Button(action: action) { actionLabel }
                        .buttonStyle(InkTokenButtonStyle(fill: nil, label: EditorBlocksTokens.link(colors), disabledFill: nil,
                                                         disabledLabel: EditorBlocksTokens.disabled(colors), focus: EditorBlocksTokens.focus(colors)))
                }
            }
            content
        }
        .padding(Tokens.Spacing.s3)
        .overlay(shape.strokeBorder(EditorBlocksTokens.embedEdge(colors), lineWidth: 1))
        .accessibilityElement(children: .contain)
    }
}

/// The text styles of the blocks for the TextKit editor: headings by level, body and links.
public enum InkEditorText {
    /// The font of a heading level (1…4), or body for 0.
    public static func font(level: Int) -> Font {
        switch level {
        case 1: .title.weight(.bold)
        case 2: .title2.weight(.semibold)
        case 3: .title3.weight(.semibold)
        case 4: .headline
        default: .body
        }
    }

    /// A wikilink: accent, underlined.
    public static func link(_ words: String, _ c: Tokens.Color) -> AttributedString {
        var text = AttributedString(words)
        text.foregroundColor = EditorBlocksTokens.link(c)
        text.underlineStyle = .single
        return text
    }
}

// MARK: Format bar

/// A format tool as a toggle (Bold, Italic) or a button (Heading): 44 pt, on with the on fill and edge.
/// Use `.toggleStyle(.inkFormatTool)`; VoiceOver: "Bold, toggle button, on".
public struct InkFormatToolStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: { configuration.label }
            .buttonStyle(InkFormatToolButtonStyle(isOn: configuration.isOn))
            .accessibilityAddTraits(configuration.isOn ? [.isToggle, .isSelected] : .isToggle)
    }
}

public extension ToggleStyle where Self == InkFormatToolStyle {
    static var inkFormatTool: InkFormatToolStyle { InkFormatToolStyle() }
}

/// A format tool that is a plain button (Heading, Link): the same look, never on.
public struct InkFormatToolButtonStyle: ButtonStyle {
    let isOn: Bool

    public init(isOn: Bool = false) {
        self.isOn = isOn
    }

    public func makeBody(configuration: Configuration) -> some View {
        InkFormatToolBody(label: configuration.label, isOn: isOn, pressed: configuration.isPressed)
    }
}

struct InkFormatToolBody<Label: View>: View {
    let label: Label
    let isOn: Bool
    let pressed: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.s + 2, style: .continuous)
        label
            .labelStyle(.iconOnly)
            .font(.body.weight(.semibold))
            .foregroundStyle(!isEnabled ? FormatBarTokens.disabled(colors) : isOn ? FormatBarTokens.onTool(colors) : FormatBarTokens.tool(colors))
            .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
            .background { if isOn { shape.fill(FormatBarTokens.onFill(colors)).padding(4) } }
            .overlay { if isOn { shape.strokeBorder(FormatBarTokens.onEdge(colors), lineWidth: 1.5).padding(4) } }
            .opacity(pressed ? 0.7 : 1)
            .contentShape(Rectangle())
            .modifier(InkFocusRing(shape: shape, color: FormatBarTokens.focus(colors), isFocused: isFocused))
            #if os(iOS)
            .hoverEffect(.highlight)
            #endif
    }
}

/// The floating format bar on iPad (a capsule with its edge over the keyboard); on iPhone put the same tools in a
/// `ToolbarItemGroup(placement: .keyboard)`. VoiceOver: "Format, toolbar".
public struct InkFormatBar<Content: View>: View {
    private let label: Text
    private let content: Content

    @Environment(\.inkColors) private var colors

    public init(_ label: Text, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    public var body: some View {
        HStack(spacing: 0) { content }
            .padding(.horizontal, Tokens.Spacing.s2)
            .background(Capsule().fill(FormatBarTokens.bar(colors)))
            .overlay(Capsule().strokeBorder(FormatBarTokens.edge(colors), lineWidth: 1))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(label)
    }
}

/// The thin line between the format bar's groups.
public struct InkFormatSeparator: View {
    @Environment(\.inkColors) private var colors

    public init() {}

    public var body: some View {
        Rectangle().fill(FormatBarTokens.separator(colors)).frame(width: 1, height: 24).padding(.horizontal, 4).accessibilityHidden(true)
    }
}

// MARK: Link suggestions

/// One note to link to: its name with the typed letters bold, and its folder.
public struct InkLinkSuggestion: Identifiable, Sendable {
    public let id: String
    let name: String
    let folder: String
    let level: Int

    /// - Parameter level: 0 for a note, 1…4 for a heading inside one (indented by level).
    public init(_ id: String, name: String, folder: String, level: Int = 0) {
        self.id = id
        self.name = name
        self.folder = folder
        self.level = level
    }
}

/// Notes to link to while typing, at the caret: up to six matches, the typed letters bold, the ready one marked
/// (Return takes it), and the last row creates the note. Our own list, so the keyboard stays with the text.
/// VoiceOver: "4 suggestions. Pendulum, Physics, selected."
public struct InkLinkSuggestions: View {
    private let suggestions: [InkLinkSuggestion]
    private let typed: String
    private let ready: Int?
    private let noMatch: Text?
    private let createLabel: Text
    private let onChoose: (String) -> Void
    private let onCreate: () -> Void

    @Environment(\.inkColors) private var colors

    /// - Parameters:
    ///   - ready: the row Return takes (the top match at first), nil when none.
    ///   - noMatch: the words when nothing matches.
    public init(_ suggestions: [InkLinkSuggestion], typed: String, ready: Int?, noMatch: Text? = nil, createLabel: Text,
                onChoose: @escaping (String) -> Void, onCreate: @escaping () -> Void) {
        self.suggestions = Array(suggestions.prefix(6))
        self.typed = typed
        self.ready = ready
        self.noMatch = noMatch
        self.createLabel = createLabel
        self.onChoose = onChoose
        self.onCreate = onCreate
    }

    /// The name with the typed letters bold where they first occur.
    static func marked(_ name: String, typed: String, _ c: Tokens.Color) -> AttributedString {
        var text = AttributedString(name)
        text.foregroundColor = LinkSuggestionsTokens.name(c)
        if !typed.isEmpty, let range = text.range(of: typed, options: .caseInsensitive) {
            text[range].inlinePresentationIntent = .stronglyEmphasized
            text[range].foregroundColor = LinkSuggestionsTokens.match(c)
        }
        return text
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            if suggestions.isEmpty, let noMatch {
                noMatch.font(.footnote).foregroundStyle(LinkSuggestionsTokens.folder(colors)).padding(Tokens.Spacing.s3)
            }
            ForEach(Array(suggestions.enumerated()), id: \.element.id) { index, item in
                row(item, isReady: index == ready)
            }
            Button(action: onCreate) {
                Label { createLabel } icon: { Image(systemName: "plus") }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(LinkSuggestionsTokens.create(colors))
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(Tokens.Spacing.s1)
        .frame(minWidth: 240, maxWidth: 360)
        .background(shape.fill(LinkSuggestionsTokens.panel(colors)))
        .overlay(shape.strokeBorder(LinkSuggestionsTokens.edge(colors), lineWidth: 1))
        .accessibilityElement(children: .contain)
    }

    private func row(_ item: InkLinkSuggestion, isReady: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
        return Button { onChoose(item.id) } label: {
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: item.level > 0 ? "number" : "doc.text").foregroundStyle(LinkSuggestionsTokens.icon(colors))
                    .accessibilityHidden(true)
                Text(Self.marked(item.name, typed: typed, colors)).lineLimit(1)
                Spacer(minLength: Tokens.Spacing.s2)
                Text(verbatim: item.folder).font(.footnote).lineLimit(1)
                    .foregroundStyle(isReady ? LinkSuggestionsTokens.readyText(colors) : LinkSuggestionsTokens.folder(colors))
            }
            .padding(.leading, CGFloat(item.level) * 12)
            .padding(.horizontal, Tokens.Spacing.s2)
            .frame(minHeight: Tokens.Size.hitTarget)
            .background { if isReady { shape.fill(LinkSuggestionsTokens.readyFill(colors)) } }
            .overlay { if isReady { shape.strokeBorder(LinkSuggestionsTokens.readyEdge(colors), lineWidth: 1.5) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isReady ? .isSelected : [])
    }
}

// MARK: Backlinks

/// A note that links here (or mentions this note without a link): its name and the sentence around the link with the
/// link marked. The card opens that note at the link; Link turns a mention into a link (a VoiceOver action too).
public struct InkMentionCard: View {
    private let note: Text
    private let snippet: String
    private let link: String
    private let linkLabel: Text?
    private let onOpen: () -> Void
    private let onLink: (() -> Void)?

    @Environment(\.inkColors) private var colors

    /// - Parameters:
    ///   - link: the words of the link in `snippet`, marked bold on their fill.
    ///   - linkLabel: "Link" for a mention that is not a link yet, nil for a backlink.
    public init(_ note: Text, snippet: String, link: String, linkLabel: Text? = nil, onOpen: @escaping () -> Void, onLink: (() -> Void)? = nil) {
        self.note = note
        self.snippet = snippet
        self.link = link
        self.linkLabel = linkLabel
        self.onOpen = onOpen
        self.onLink = onLink
    }

    static func marked(_ snippet: String, link: String, _ c: Tokens.Color) -> AttributedString {
        var text = AttributedString(snippet)
        text.foregroundColor = BacklinksTokens.snippet(c)
        if !link.isEmpty, let range = text.range(of: link) {
            text[range].foregroundColor = BacklinksTokens.mark(c)
            text[range].backgroundColor = BacklinksTokens.markFill(c)
            text[range].inlinePresentationIntent = .stronglyEmphasized
        }
        return text
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        HStack(alignment: .top, spacing: Tokens.Spacing.s2) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 4) {
                    Label { note } icon: { Image(systemName: "doc.text").foregroundStyle(BacklinksTokens.icon(colors)) }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(BacklinksTokens.note(colors))
                    Text(Self.marked(snippet, link: link, colors)).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .modifier(InkOptionalAction(label: linkLabel, action: onLink))
            if let linkLabel, let onLink {
                Button(action: onLink) { linkLabel }
                    .buttonStyle(InkTokenButtonStyle(fill: nil, label: BacklinksTokens.action(colors), disabledFill: nil,
                                                     disabledLabel: BacklinksTokens.disabled(colors), focus: BacklinksTokens.focus(colors)))
            }
        }
        .padding(Tokens.Spacing.s3)
        .background(shape.fill(BacklinksTokens.card(colors)))
        .overlay(shape.strokeBorder(BacklinksTokens.cardEdge(colors), lineWidth: 1))
    }
}

/// A custom VoiceOver action when there is one.
struct InkOptionalAction: ViewModifier {
    let label: Text?
    let action: (() -> Void)?

    func body(content: Content) -> some View {
        if let label, let action {
            content.accessibilityAction(named: label, action)
        } else {
            content
        }
    }
}

/// The Backlinks heading with its count, and the index bar while the vault is still being read.
public struct InkBacklinksHeader: View {
    private let title: Text
    private let progress: (label: Text, value: Double)?

    @Environment(\.inkColors) private var colors

    public init(_ title: Text, progress: (label: Text, value: Double)? = nil) {
        self.title = title
        self.progress = progress
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
            title.font(.headline).foregroundStyle(BacklinksTokens.title(colors)).accessibilityAddTraits(.isHeader)
            if let progress {
                progress.label.font(.footnote).foregroundStyle(BacklinksTokens.word(colors))
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(BacklinksTokens.track(colors))
                        Capsule().fill(BacklinksTokens.progress(colors)).frame(width: proxy.size.width * min(max(progress.value, 0), 1))
                    }
                }
                .frame(height: 4)
                .accessibilityHidden(true)
            }
        }
    }
}

// MARK: Note info

/// One property of a note (its front matter): the name with its icon and the value, which edits in place; long values
/// wrap under the name. VoiceOver: "Tags: physics, lab. Button."
public struct InkPropertyRow<Value: View>: View {
    private let name: Text
    private let systemImage: String
    private let value: Value

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(_ name: Text, systemImage: String, @ViewBuilder value: () -> Value) {
        self.name = name
        self.systemImage = systemImage
        self.value = value()
    }

    public var body: some View {
        let key = Label { name } icon: { Image(systemName: systemImage).foregroundStyle(NoteInfoTokens.keyIcon(colors)) }
            .font(.subheadline).foregroundStyle(NoteInfoTokens.key(colors))
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) { key; value }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) { key.frame(width: 120, alignment: .leading); value; Spacer(minLength: 0) }
                    VStack(alignment: .leading, spacing: 4) { key; value }
                }
            }
        }
        .frame(minHeight: Tokens.Size.hitTarget)
        .foregroundStyle(NoteInfoTokens.value(colors))
    }
}

/// A list value as chips (tags), each with its edge.
public struct InkPropertyTags: View {
    private let tags: [String]

    @Environment(\.inkColors) private var colors

    public init(_ tags: [String]) {
        self.tags = tags
    }

    public var body: some View {
        InkFlowLayout(spacing: 6) {
            ForEach(tags, id: \.self) { tag in
                Text(verbatim: tag).font(.footnote).foregroundStyle(NoteInfoTokens.value(colors))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .overlay(Capsule().strokeBorder(NoteInfoTokens.tagEdge(colors), lineWidth: 1))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: tags.joined(separator: ", ")))
    }
}

/// A property type in Add property: its name and what it holds, the chosen one checked.
/// VoiceOver: "Date, a day, selected".
public struct InkPropertyTypeRow: View {
    private let name: Text
    private let holds: Text
    private let isSelected: Bool
    private let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(_ name: Text, holds: Text, isSelected: Bool, action: @escaping () -> Void) {
        self.name = name
        self.holds = holds
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    name.foregroundStyle(isEnabled ? NoteInfoTokens.value(colors) : NoteInfoTokens.disabled(colors))
                    holds.font(.footnote).foregroundStyle(isEnabled ? NoteInfoTokens.detail(colors) : NoteInfoTokens.disabled(colors))
                }
                Spacer()
                Image(systemName: "checkmark").foregroundStyle(NoteInfoTokens.typeCheck(colors)).opacity(isSelected ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: Local graph

/// A node of the local graph: a note (circle), a handwriting page (square) or a file (diamond), at its place (0…1 of
/// the graph), with its link count.
public struct InkGraphNode: Identifiable, Sendable {
    public enum Kind: String, Sendable { case note, handwriting, file }

    public let id: String
    let name: String
    let kind: Kind
    let links: Int
    let place: CGPoint
    let available: Bool

    public init(_ id: String, name: String, kind: Kind, links: Int, place: CGPoint, available: Bool = true) {
        self.id = id
        self.name = name
        self.kind = kind
        self.links = links
        self.place = place
        self.available = available
    }
}

/// The notes this note links with, as a small graph: the current note in the middle, the others by kind, lines
/// between them, each node a button for VoiceOver ("Lab 3: springs, note, 2 links, button"). Tap a node to choose it.
public struct InkLocalGraph: View {
    private let nodes: [InkGraphNode]
    private let edges: [(String, String)]
    private let current: String
    @Binding private var selection: String?
    private let describe: (InkGraphNode) -> Text

    static let size: CGFloat = 22

    @Environment(\.inkColors) private var colors

    /// - Parameter describe: what VoiceOver says for a node ("Lab 3: springs, note, 2 links").
    public init(nodes: [InkGraphNode], edges: [(String, String)], current: String, selection: Binding<String?>,
                describe: @escaping (InkGraphNode) -> Text) {
        self.nodes = nodes
        self.edges = edges
        self.current = current
        _selection = selection
        self.describe = describe
    }

    public var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let at: (InkGraphNode) -> CGPoint = { CGPoint(x: $0.place.x * size.width, y: $0.place.y * size.height) }
            let byID = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
            ZStack(alignment: .topLeading) {
                Path { path in
                    for (a, b) in edges {
                        guard let from = byID[a], let to = byID[b] else { continue }
                        path.move(to: at(from))
                        path.addLine(to: at(to))
                    }
                }
                .stroke(LocalGraphTokens.line(colors), lineWidth: 1.5)
                .accessibilityHidden(true)
                ForEach(nodes) { node in
                    InkGraphNodeView(node: node, isCurrent: node.id == current, isSelected: node.id == selection) {
                        selection = node.id
                    }
                    .position(at(node))
                    .accessibilityLabel(describe(node))
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// One node: its shape by kind, the current note filled, the chosen one ringed, its name under it.
struct InkGraphNodeView: View {
    let node: InkGraphNode
    let isCurrent: Bool
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                ZStack {
                    InkGraphShape(kind: node.kind)
                        .fill(isCurrent ? LocalGraphTokens.current(colors) : node.available ? LocalGraphTokens.node(colors) : LocalGraphTokens.disabledFill(colors))
                    InkGraphShape(kind: node.kind).stroke(node.available ? LocalGraphTokens.nodeEdge(colors) : LocalGraphTokens.disabled(colors), lineWidth: 1.5)
                    if isSelected {
                        InkGraphShape(kind: node.kind).stroke(LocalGraphTokens.ring(colors), lineWidth: 2.5).padding(-4)
                    }
                }
                .frame(width: InkLocalGraph.size, height: InkLocalGraph.size)
                Text(verbatim: node.name).font(.caption2).lineLimit(1)
                    .foregroundStyle(isCurrent ? LocalGraphTokens.currentLabel(colors) : LocalGraphTokens.label(colors))
                    .fixedSize()
            }
            .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Circle for a note, square for a handwriting page, diamond for a file.
public struct InkGraphShape: Shape {
    let kind: InkGraphNode.Kind

    public init(kind: InkGraphNode.Kind) {
        self.kind = kind
    }

    public func path(in rect: CGRect) -> Path {
        switch kind {
        case .note: return Path(ellipseIn: rect)
        case .handwriting: return Path(roundedRect: rect, cornerRadius: 3)
        case .file:
            var p = Path()
            p.move(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
            p.closeSubpath()
            return p
        }
    }
}

/// The legend in words: each kind's shape and its name.
public struct InkGraphLegend: View {
    private let items: [(InkGraphNode.Kind, Text)]

    @Environment(\.inkColors) private var colors

    public init(_ items: [(InkGraphNode.Kind, Text)]) {
        self.items = items
    }

    public var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(spacing: 4) {
                    InkGraphShape(kind: item.0).stroke(LocalGraphTokens.legendMark(colors), lineWidth: 1.5).frame(width: 10, height: 10)
                    item.1
                }
            }
        }
        .font(.caption)
        .foregroundStyle(LocalGraphTokens.legend(colors))
    }
}

/// A chosen node's card: its name, kind and links, and Open (off when the file isn't on this device).
public struct InkGraphCard: View {
    private let title: Text
    private let meta: Text
    private let openLabel: Text
    private let onOpen: () -> Void

    @Environment(\.inkColors) private var colors

    public init(_ title: Text, meta: Text, openLabel: Text, onOpen: @escaping () -> Void) {
        self.title = title
        self.meta = meta
        self.openLabel = openLabel
        self.onOpen = onOpen
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                title.font(.subheadline.weight(.semibold)).foregroundStyle(LocalGraphTokens.cardTitle(colors))
                meta.font(.footnote).foregroundStyle(LocalGraphTokens.cardMeta(colors))
            }
            Spacer()
            Button(action: onOpen) { openLabel }
                .buttonStyle(InkTokenButtonStyle(fill: LocalGraphTokens.`open`(colors), label: LocalGraphTokens.openLabel(colors),
                                                 disabledFill: LocalGraphTokens.disabledFill(colors), disabledLabel: LocalGraphTokens.disabled(colors),
                                                 focus: LocalGraphTokens.focus(colors)))
        }
        .padding(Tokens.Spacing.s3)
        .background(shape.fill(LocalGraphTokens.card(colors)))
        .overlay(shape.strokeBorder(LocalGraphTokens.cardEdge(colors), lineWidth: 1))
    }
}
