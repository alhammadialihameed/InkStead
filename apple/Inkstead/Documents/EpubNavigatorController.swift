// SPDX-License-Identifier: GPL-3.0-or-later

// The EPUB page on Readium's navigator (DOC-08, DOC-09). This file imports
// UIKit and Readium only: Readium has its own `Color`, `Link` and `Theme`,
// which would clash with SwiftUI's in the same file.

import Foundation
import UIKit

/// What the SwiftUI reader asks of the page.
@MainActor
protocol EpubNavigating: AnyObject {
    func go(toHref href: String)
    func go(toProgression progression: Double)
    func go(toHighlight highlight: DocHighlight)
    func goForward()
    func goBackward()
    func apply(fontScale: Double, theme: EpubTheme, scroll: Bool, layout: EpubLayout)
    func show(_ highlights: [DocHighlight])
}

/// What the page tells the reader.
@MainActor
protocol EpubNavigatorEvents: AnyObject {
    func publicationOpened(title: String, toc: [DocOutlineItem], positionCount: Int, rightToLeft: Bool)
    func publicationFailed(_ message: String)
    func locationChanged(_ position: EpubPosition, page: Int?, chapter: String?)
    /// A text selection to highlight; `cfi` holds the location (see `EpubPosition.cfi`).
    func highlightRequested(quote: String, cfi: String, color: String?, withNote: Bool)
    func highlightTapped(id: String)
    /// Where each chapter file starts in the positions and how many it has.
    func positionsCounted(_ chapters: [EpubChapterPositions])
    /// The cover and the authors, once read.
    func detailsLoaded(author: String?, cover: UIImage?)
    /// A note reference was tapped: its text, the reference mark and where the note lives.
    func footnoteTapped(text: String, mark: String?, href: String)
    /// A tap in the middle of the page, away from the page-turn edges.
    func middleTapped()
}

/// The positions of one chapter file (Readium's positions are about a page of text each).
struct EpubChapterPositions: Equatable {
    var href: String
    /// The first position (1-based) and how many there are.
    var start: Int
    var count: Int
}

/// The text and display choices of flow 4 (ePub A1) besides size and theme.
struct EpubLayout: Equatable {
    enum Font: String, CaseIterable, Identifiable {
        case publisher, serif, sans, dyslexia, arabic
        var id: String { rawValue }
    }

    enum Spacing: String, CaseIterable, Identifiable {
        case tight, normal, loose
        var id: String { rawValue }
        /// The line heights of ePub A1: 1.4, 1.63 and 1.9 times the text size.
        var lineHeight: Double {
            switch self {
            case .tight: 1.4
            case .normal: 1.63
            case .loose: 1.9
            }
        }
    }

    enum Margins: String, CaseIterable, Identifiable {
        case narrow, normal, wide
        var id: String { rawValue }
        var pageMargins: Double {
            switch self {
            case .narrow: 0.5
            case .normal: 1.0
            case .wide: 1.6
            }
        }
    }

    var font: Font = .publisher
    var spacing: Spacing = .normal
    var margins: Margins = .normal
    var justify = true
    var hyphenate = true
    var twoColumns = true
}

/// The reader's page theme (DOC-08, design/dark-pages.md).
///
/// `auto` is the default and is never stored as a choice: it follows the app.
/// A light app gives a white page. A dark app gives a white page with
/// "Pages in dark theme" on Paper (the default) and the tinted page
/// (`page-tinted`, text by rule 1) with Tinted. A theme the reader picks in
/// the "Aa" panel always wins over that, for that book and as the default for
/// books without their own pick.
enum EpubTheme: String, CaseIterable, Identifiable {
    case auto, light, sepia, dark, black
    var id: String { rawValue }

    /// The theme the page is drawn in: never `auto`.
    func resolved(appDark: Bool, darkPages: Bool) -> EpubTheme {
        guard self == .auto else { return self }
        return appDark && darkPages ? .dark : .light
    }

    /// Page and text colors as RGB hex, for the page and the "Aa" swatches.
    /// `dark` is the tinted page of design/dark-pages.md; `black` is pure black.
    var pageHex: Int {
        switch self {
        case .auto, .light: 0xFFFFFF
        case .sepia: 0xFAF4E8
        case .dark: EpubTint.page
        case .black: 0x000000
        }
    }

    var textHex: Int {
        switch self {
        case .auto, .light, .sepia: 0x121212
        case .dark: EpubTint.neutralInk(lightness: 0)
        case .black: 0xFEFEFE
        }
    }

    /// Highlight fill opacity: dimmed on the tinted page (dark-pages.md rule 4).
    var highlightAlpha: Double {
        self == .dark ? EpubTint.highlightAlpha * EpubTint.highlightDim : EpubTint.highlightAlpha
    }
}

/// The tinted page of design/dark-pages.md, for the ePub reader.
enum EpubTint {
    /// `page-tinted` (dark).
    static let page = 0x25292A
    /// `ink-display-cap` (dark).
    static let displayCap = 0xECECEC
    /// Highlight fill opacity on a white page, and the rule 4 factor on a tinted one.
    static let highlightAlpha = 0.38
    static let highlightDim = 0.62

    /// Rule 1: neutral ink of HSL lightness `lightness` is shown as
    /// mix(ink-display-cap, page-tinted, lightness). Book text (black) gives
    /// `ink-display-cap`.
    static func neutralInk(lightness: Double) -> Int {
        mix(displayCap, page, lightness)
    }

    /// `a` blended toward `b` by `t` (0 gives `a`, 1 gives `b`).
    static func mix(_ a: Int, _ b: Int, _ t: Double) -> Int {
        let t = min(max(t, 0), 1)
        func channel(_ shift: Int) -> Int {
            let x = Double((a >> shift) & 0xFF), y = Double((b >> shift) & 0xFF)
            return Int((x + (y - x) * t).rounded()) << shift
        }
        return channel(16) | channel(8) | channel(0)
    }

    /// WCAG 2 contrast ratio of two RGB hex colors.
    static func contrast(_ a: Int, _ b: Int) -> Double {
        func luminance(_ c: Int) -> Double {
            func lin(_ v: Int) -> Double {
                let s = Double(v) / 255
                return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * lin((c >> 16) & 0xFF) + 0.7152 * lin((c >> 8) & 0xFF) + 0.0722 * lin(c & 0xFF)
        }
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }
}

/// Mixed-direction books (an English paragraph in an Arabic book, or the
/// other way round): each block takes its direction from its first strong
/// character, so its full stop lands at its own end. The page progression
/// and the book's own `dir` stay as they are.
enum EpubBidi {
    static let css = "p, li, dd, dt, h1, h2, h3, h4, h5, h6, blockquote, div, figcaption, caption, td, th, pre { unicode-bidi: plaintext; }"

    /// Adds `css` to every chapter once, after the book's own style sheets.
    static let script = """
    (function () {
      if (document.getElementById('inkstead-bidi')) { return; }
      var style = document.createElement('style');
      style.id = 'inkstead-bidi';
      style.textContent = '\(css)';
      (document.head || document.documentElement).appendChild(style);
    })();
    """
}

#if canImport(ReadiumNavigator) && canImport(ReadiumStreamer) && canImport(ReadiumShared)
import ReadiumNavigator
import ReadiumShared
import ReadiumStreamer
import WebKit

/// Opens the book with Readium and hosts its EPUB navigator.
final class EpubNavigatorController: UIViewController, EpubNavigating, EPUBNavigatorDelegate {
    private let fileURL: URL
    private let initial: EpubPosition?
    private var preferences: EPUBPreferences
    private weak var events: EpubNavigatorEvents?

    private var publication: Publication?
    private var navigator: EPUBNavigatorViewController?
    private var pendingHighlights: [DocHighlight] = []
    private let decorationGroup = "highlights"
    /// The resolved theme (never `auto`); decides the highlight style.
    private var theme: EpubTheme
    private static let tintedHighlight: Decoration.Style.Id = "inkstead-highlight-tinted"
    /// Turns pages from the edges and the arrow keys; kept so it stays bound.
    private let adapter = DirectionalNavigationAdapter()
    private var middleTap: InputObservableToken?

    init(fileURL: URL, initial: EpubPosition?, fontScale: Double, theme: EpubTheme, scroll: Bool, layout: EpubLayout, events: EpubNavigatorEvents) {
        self.fileURL = fileURL
        self.initial = initial
        self.theme = theme
        preferences = EPUBPreferences(fontSize: fontScale, scroll: scroll)
        self.events = events
        EpubNavigatorController.style(&preferences, theme)
        EpubNavigatorController.lay(&preferences, layout)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        Task { await open() }
    }

    private func open() async {
        let http = DefaultHTTPClient()
        let assetRetriever = AssetRetriever(httpClient: http)
        let opener = PublicationOpener(
            parser: DefaultPublicationParser(httpClient: http, assetRetriever: assetRetriever, pdfFactory: DefaultPDFDocumentFactory())
        )
        guard let url = FileURL(url: fileURL) else {
            events?.publicationFailed(L10n.tr("This book can't be opened"))
            return
        }
        let asset: Asset
        switch await assetRetriever.retrieve(url: url) {
        case .success(let retrieved): asset = retrieved
        case .failure:
            events?.publicationFailed(L10n.tr("This book can't be opened"))
            return
        }
        let publication: Publication
        switch await opener.open(asset: asset, allowUserInteraction: false, sender: self) {
        case .success(let opened): publication = opened
        case .failure:
            events?.publicationFailed(L10n.tr("This book can't be opened"))
            return
        }
        // DOC-08: books with DRM are not opened.
        guard !publication.isRestricted, !publication.isProtected else {
            events?.publicationFailed(L10n.tr("This book is DRM-protected. Inkstead can't open it."))
            return
        }
        self.publication = publication

        let start = await startLocator(in: publication)
        var templates = HTMLDecorationTemplate.defaultTemplates(alpha: EpubTint.highlightAlpha)
        let padding = UIEdgeInsets(top: 0, left: 1, bottom: 0, right: 1)
        // dark-pages.md rule 4: on the tinted page the fill is dimmed, without a blend mode.
        templates[Self.tintedHighlight] = .highlight(
            defaultTint: .yellow, padding: padding, lineWeight: 2, cornerRadius: 3,
            alpha: EpubTint.highlightAlpha * EpubTint.highlightDim
        )
        let config = EPUBNavigatorViewController.Configuration(
            preferences: preferences,
            editingActions: EditingAction.defaultActions + [
                EditingAction(title: L10n.tr("Highlight"), action: #selector(highlightSelection)),
                EditingAction(title: L10n.tr("Add note"), action: #selector(noteOnSelection)),
            ],
            decorationTemplates: templates
        )
        do {
            let navigator = try EPUBNavigatorViewController(publication: publication, initialLocation: start, config: config)
            navigator.delegate = self
            addChild(navigator)
            navigator.view.frame = view.bounds
            navigator.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(navigator.view)
            navigator.didMove(toParent: self)
            // Tap the edges or press the arrow keys to turn pages.
            adapter.bind(to: navigator)
            // The middle of the page shows and hides the bars (flow 4, ePub A2).
            middleTap = navigator.addObserver(.tap { [weak self] _ in
                self?.events?.middleTapped()
                return false
            })
            navigator.observeDecorationInteractions(inGroup: decorationGroup) { [weak self] event in
                self?.events?.highlightTapped(id: event.decoration.id)
            }
            self.navigator = navigator
            show(pendingHighlights)
        } catch {
            events?.publicationFailed(L10n.tr("This book can't be opened"))
            return
        }

        let toc = (try? await publication.tableOfContents().get()) ?? []
        var items: [DocOutlineItem] = []
        func walk(_ links: [ReadiumShared.Link], level: Int) {
            for link in links {
                items.append(DocOutlineItem(index: items.count, title: link.title ?? "", level: level, page: nil, href: link.href))
                walk(link.children, level: level + 1)
            }
        }
        walk(toc, level: 0)
        let all = (try? await publication.positions().get()) ?? []
        let rtl = publication.metadata.readingProgression == .rtl
        events?.publicationOpened(
            title: publication.metadata.title ?? fileURL.deletingPathExtension().lastPathComponent,
            toc: items, positionCount: all.count, rightToLeft: rtl
        )
        var chapters: [EpubChapterPositions] = []
        for (i, locator) in all.enumerated() {
            let href = locator.href.string
            if chapters.last?.href == href {
                chapters[chapters.count - 1].count += 1
            } else {
                chapters.append(EpubChapterPositions(href: href, start: i + 1, count: 1))
            }
        }
        events?.positionsCounted(chapters)
        let author = publication.metadata.authors.map(\.name).filter { !$0.isEmpty }.joined(separator: ", ")
        let cover = try? await publication.cover().get()
        events?.detailsLoaded(author: author.isEmpty ? nil : author, cover: cover)
    }

    /// The saved position: a Readium locator when this app wrote it, else the chapter and progression.
    private func startLocator(in publication: Publication) async -> Locator? {
        guard let initial else { return nil }
        if initial.cfi.hasPrefix("{"), let locator = try? Locator(jsonString: initial.cfi) {
            return locator
        }
        if initial.progression > 0, let locator = await publication.locate(progression: initial.progression) {
            return locator
        }
        if let link = link(for: initial.href) {
            return await publication.locate(link)
        }
        return nil
    }

    private func link(for href: String) -> ReadiumShared.Link? {
        guard let publication else { return nil }
        let bare = href.split(separator: "#", maxSplits: 1).first.map(String.init) ?? href
        guard let url = URL(string: href) ?? URL(string: bare) else { return nil }
        let any = AnyURL(url: url)
        return publication.linkWithHREF(any)
    }

    /// Readium's theme plus our page and text colors for `theme` (resolved, never `auto`).
    /// Font, spacing, margins, alignment, hyphens and columns (flow 4, ePub A1).
    private static func lay(_ preferences: inout EPUBPreferences, _ layout: EpubLayout) {
        // The reader's spacing and alignment only apply over the book's own styles.
        preferences.publisherStyles = false
        switch layout.font {
        case .publisher: preferences.fontFamily = nil
        case .serif: preferences.fontFamily = .iowanOldStyle
        case .sans: preferences.fontFamily = .sansSerif
        case .dyslexia: preferences.fontFamily = .openDyslexic
        case .arabic: preferences.fontFamily = FontFamily(rawValue: "Geeza Pro")
        }
        preferences.lineHeight = layout.spacing.lineHeight
        preferences.pageMargins = layout.margins.pageMargins
        preferences.textAlign = layout.justify ? .justify : .start
        preferences.hyphens = layout.hyphenate
        preferences.columnCount = layout.twoColumns ? .auto : .one
    }

    private static func style(_ preferences: inout EPUBPreferences, _ theme: EpubTheme) {
        switch theme {
        case .auto, .light:
            preferences.theme = .light
            preferences.backgroundColor = nil
            preferences.textColor = nil
        case .sepia:
            preferences.theme = .sepia
            preferences.backgroundColor = nil
            preferences.textColor = nil
        case .dark:
            preferences.theme = .dark
            preferences.backgroundColor = ReadiumNavigator.Color(hex: String(format: "#%06X", theme.pageHex)) // ink-content: the reader theme's page, handed to Readium
            preferences.textColor = ReadiumNavigator.Color(hex: String(format: "#%06X", theme.textHex)) // ink-content: the reader theme's text, handed to Readium
        case .black:
            preferences.theme = .dark
            preferences.backgroundColor = nil
            preferences.textColor = nil
        }
    }

    // MARK: EpubNavigating

    func go(toHref href: String) {
        guard let navigator, let link = link(for: href) else { return }
        Task { _ = await navigator.go(to: link) }
    }

    func go(toProgression progression: Double) {
        guard let navigator, let publication else { return }
        Task {
            if let locator = await publication.locate(progression: min(max(progression, 0), 1)) {
                _ = await navigator.go(to: locator)
            }
        }
    }

    func go(toHighlight highlight: DocHighlight) {
        guard let navigator, let cfi = highlight.cfi, let locator = try? Locator(jsonString: cfi) else { return }
        Task { _ = await navigator.go(to: locator) }
    }

    func goForward() {
        guard let navigator else { return }
        Task { _ = await navigator.goForward() }
    }

    func goBackward() {
        guard let navigator else { return }
        Task { _ = await navigator.goBackward() }
    }

    func apply(fontScale: Double, theme: EpubTheme, scroll: Bool, layout: EpubLayout) {
        preferences.fontSize = fontScale
        Self.style(&preferences, theme)
        Self.lay(&preferences, layout)
        preferences.scroll = scroll
        navigator?.submitPreferences(preferences)
        if theme != self.theme {
            self.theme = theme
            show(pendingHighlights)
        }
    }

    /// Highlights as decorations; they move with the text at any size (DOC-09).
    func show(_ highlights: [DocHighlight]) {
        pendingHighlights = highlights
        guard let navigator else { return }
        let tinted = theme == .dark
        let decorations = highlights.compactMap { highlight -> Decoration? in
            guard let cfi = highlight.cfi, cfi.hasPrefix("{"), let locator = try? Locator(jsonString: cfi) else { return nil }
            let color = InkColor(hex: highlight.color) ?? InkColor(red: 1, green: 0.88, blue: 0.3)
            let tint = UIColor(red: color.red, green: color.green, blue: color.blue, alpha: 1) // ink-content: the highlight's own color
            let style = tinted
                ? Decoration.Style(id: Self.tintedHighlight, config: Decoration.Style.HighlightConfig(tint: tint))
                : .highlight(tint: tint)
            return Decoration(id: highlight.id, locator: locator, style: style)
        }
        navigator.apply(decorations: decorations, in: decorationGroup)
    }

    // MARK: Selection

    @objc private func highlightSelection() {
        requestHighlight(withNote: false)
    }

    @objc private func noteOnSelection() {
        requestHighlight(withNote: true)
    }

    private func requestHighlight(withNote: Bool) {
        guard let navigator, let selection = navigator.currentSelection else { return }
        let locator = selection.locator
        let quote = locator.text.highlight ?? ""
        guard let json = try? locator.jsonString() else { return }
        events?.highlightRequested(quote: quote, cfi: json, color: nil, withNote: withNote)
        navigator.clearSelection()
    }

    // MARK: EPUBNavigatorDelegate

    func navigator(_ navigator: EPUBNavigatorViewController, setupUserScripts userContentController: WKUserContentController) {
        userContentController.addUserScript(
            WKUserScript(source: EpubBidi.script, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        )
    }

    func navigator(_ navigator: Navigator, locationDidChange locator: Locator) {
        let json = (try? locator.jsonString()) ?? ""
        let progression = locator.locations.totalProgression ?? 0
        let position = EpubPosition(href: locator.href.string, cfi: json, progression: progression)
        events?.locationChanged(position, page: locator.locations.position, chapter: locator.title)
    }

    func navigator(_ navigator: Navigator, presentError error: NavigatorError) {
        events?.publicationFailed(error.localizedDescription)
    }

    /// A footnote shows in the reader's popover instead of turning the page (flow 4, ePub A2).
    func navigator(_ navigator: Navigator, shouldNavigateToNoteAt link: ReadiumShared.Link, content: String, referrer: String?) -> Bool {
        let text = Self.plainText(html: content)
        guard !text.isEmpty else { return true }
        let mark = referrer.map { Self.plainText(html: $0) }.flatMap { $0.isEmpty ? nil : $0 }
        events?.footnoteTapped(text: text, mark: mark, href: link.href)
        return false
    }

    /// The text of a bit of HTML, without the tags.
    static func plainText(html: String) -> String {
        guard let data = html.data(using: .utf8),
              let attributed = try? NSAttributedString(
                  data: data,
                  options: [.documentType: NSAttributedString.DocumentType.html, .characterEncoding: String.Encoding.utf8.rawValue],
                  documentAttributes: nil
              ) else {
            return html.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return attributed.string.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

#else

/// Without the Readium packages the reader says so instead of showing the book.
final class EpubNavigatorController: UIViewController, EpubNavigating {
    private weak var events: EpubNavigatorEvents?

    init(fileURL: URL, initial: EpubPosition?, fontScale: Double, theme: EpubTheme, scroll: Bool, layout: EpubLayout, events: EpubNavigatorEvents) {
        self.events = events
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        events?.publicationFailed(L10n.tr("This build of Inkstead has no ePub reader"))
    }

    func go(toHref href: String) {}
    func go(toProgression progression: Double) {}
    func go(toHighlight highlight: DocHighlight) {}
    func goForward() {}
    func goBackward() {}
    func apply(fontScale: Double, theme: EpubTheme, scroll: Bool, layout: EpubLayout) {}
    func show(_ highlights: [DocHighlight]) {}
}
#endif
