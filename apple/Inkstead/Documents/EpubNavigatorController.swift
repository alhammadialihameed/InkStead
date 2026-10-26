// SPDX-License-Identifier: GPL-3.0-or-later

// The EPUB page on Readium's navigator (DOC-08, DOC-09). This file imports
// UIKit and Readium only: Readium has its own `Color`, `Link` and `Theme`,
// which would clash with SwiftUI's in the same file.

import UIKit

/// What the SwiftUI reader asks of the page.
@MainActor
protocol EpubNavigating: AnyObject {
    func go(toHref href: String)
    func go(toProgression progression: Double)
    func go(toHighlight highlight: DocHighlight)
    func goForward()
    func goBackward()
    func apply(fontScale: Double, theme: EpubTheme, scroll: Bool)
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
}

enum EpubTheme: String, CaseIterable, Identifiable {
    case light, sepia, dark
    var id: String { rawValue }
}

#if canImport(ReadiumNavigator) && canImport(ReadiumStreamer) && canImport(ReadiumShared)
import ReadiumNavigator
import ReadiumShared
import ReadiumStreamer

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

    init(fileURL: URL, initial: EpubPosition?, fontScale: Double, theme: EpubTheme, scroll: Bool, events: EpubNavigatorEvents) {
        self.fileURL = fileURL
        self.initial = initial
        preferences = EPUBPreferences(fontSize: fontScale, scroll: scroll, theme: EpubNavigatorController.readiumTheme(theme))
        self.events = events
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
        let config = EPUBNavigatorViewController.Configuration(
            preferences: preferences,
            editingActions: EditingAction.defaultActions + [
                EditingAction(title: L10n.tr("Highlight"), action: #selector(highlightSelection)),
                EditingAction(title: L10n.tr("Add note"), action: #selector(noteOnSelection)),
            ]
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
            DirectionalNavigationAdapter().bind(to: navigator)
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
        let positions = (try? await publication.positions().get().count) ?? 0
        let rtl = publication.metadata.readingProgression == .rtl
        events?.publicationOpened(
            title: publication.metadata.title ?? fileURL.deletingPathExtension().lastPathComponent,
            toc: items, positionCount: positions, rightToLeft: rtl
        )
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

    private static func readiumTheme(_ theme: EpubTheme) -> ReadiumNavigator.Theme {
        switch theme {
        case .light: .light
        case .sepia: .sepia
        case .dark: .dark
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

    func apply(fontScale: Double, theme: EpubTheme, scroll: Bool) {
        preferences.fontSize = fontScale
        preferences.theme = Self.readiumTheme(theme)
        preferences.scroll = scroll
        navigator?.submitPreferences(preferences)
    }

    /// Highlights as decorations; they move with the text at any size (DOC-09).
    func show(_ highlights: [DocHighlight]) {
        guard let navigator else {
            pendingHighlights = highlights
            return
        }
        let decorations = highlights.compactMap { highlight -> Decoration? in
            guard let cfi = highlight.cfi, cfi.hasPrefix("{"), let locator = try? Locator(jsonString: cfi) else { return nil }
            let color = InkColor(hex: highlight.color) ?? InkColor(red: 1, green: 0.88, blue: 0.3)
            let tint = UIColor(red: color.red, green: color.green, blue: color.blue, alpha: 1)
            return Decoration(id: highlight.id, locator: locator, style: .highlight(tint: tint))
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

    func navigator(_ navigator: Navigator, locationDidChange locator: Locator) {
        let json = (try? locator.jsonString()) ?? ""
        let progression = locator.locations.totalProgression ?? 0
        let position = EpubPosition(href: locator.href.string, cfi: json, progression: progression)
        events?.locationChanged(position, page: locator.locations.position, chapter: locator.title)
    }

    func navigator(_ navigator: Navigator, presentError error: NavigatorError) {
        events?.publicationFailed(error.localizedDescription)
    }
}

#else

/// Without the Readium packages the reader says so instead of showing the book.
final class EpubNavigatorController: UIViewController, EpubNavigating {
    private weak var events: EpubNavigatorEvents?

    init(fileURL: URL, initial: EpubPosition?, fontScale: Double, theme: EpubTheme, scroll: Bool, events: EpubNavigatorEvents) {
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
    func apply(fontScale: Double, theme: EpubTheme, scroll: Bool) {}
    func show(_ highlights: [DocHighlight]) {}
}
#endif
