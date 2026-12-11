// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit
import WebKit

/// The reading view (MD-01): the core's HTML in a web view, styled with the
/// design tokens. JavaScript is off; links come back through `onOpenLink`.
struct ReadingView: UIViewRepresentable {
    let html: String
    let colors: Tokens.Color
    let isRightToLeft: Bool
    let onOpenLink: (MarkdownLinkTarget) -> Void
    /// A path the core resolved (`inkstead://open?path=`), to open as is.
    let onOpenPath: (String) -> Void
    /// The first page has been laid out; until then the web view stays
    /// hidden, so it never shows an empty frame (item 14d).
    var onReady: () -> Void = {}

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.dataDetectorTypes = []
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.backgroundColor = .clear
        view.navigationDelegate = context.coordinator
        view.accessibilityIdentifier = "markdown.reading"
        // Hidden until the first page is drawn; later pages replace the
        // shown one only once they are ready, as WebKit does by itself.
        view.alpha = 0
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        context.coordinator.onOpenLink = onOpenLink
        context.coordinator.onOpenPath = onOpenPath
        context.coordinator.onReady = onReady
        let settings = KnowledgeSettings.shared
        let codeClass = [settings.codeLineNumbers ? "code-ln" : "", settings.codeWrap ? "code-wrap" : ""]
            .filter { !$0.isEmpty }.joined(separator: " ")
        let page = ReadingPage.document(body: html, colors: colors, rightToLeft: isRightToLeft, bodyClass: codeClass,
                                        lumen: LumenMarkdown.isOn)
        guard page != context.coordinator.loaded else { return }
        context.coordinator.loaded = page
        context.coordinator.load(page, in: view)
    }

    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        coordinator.cleanUp()
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        var loaded = ""
        var onOpenLink: (MarkdownLinkTarget) -> Void = { _ in }
        var onOpenPath: (String) -> Void = { _ in }
        var onReady: () -> Void = {}
        private var file: URL?
        private var isShown = false

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            show(webView)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            show(webView)
        }

        /// After the load, wait for one layout pass so the first frame on
        /// screen already holds the text.
        private func show(_ view: WKWebView) {
            guard !isShown else { return }
            isShown = true
            DispatchQueue.main.async { [weak self, weak view] in
                view?.alpha = 1
                self?.onReady()
            }
        }

        /// Loads from a file in app caches so `file://` images inside the
        /// library can be shown; the web view may read the app's container.
        func load(_ page: String, in view: WKWebView) {
            let folder = URL.cachesDirectory.appendingPathComponent("Reading", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            ReadingPage.copyFonts(to: folder)
            _ = ReadingRender.copyKatex(to: folder)
            let url = file ?? folder.appendingPathComponent(UUID().uuidString + ".html")
            file = url
            do {
                try Data(page.utf8).write(to: url, options: .atomic)
                view.loadFileURL(url, allowingReadAccessTo: URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true))
            } catch {
                view.loadHTMLString(page, baseURL: nil)
            }
        }

        func cleanUp() {
            if let file { try? FileManager.default.removeItem(at: file) }
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = action.request.url else { return .cancel }
            if url.isFileURL, action.navigationType == .other {
                return .allow
            }
            if url.scheme == "inkstead" {
                handleInternal(url)
            } else if url.scheme == "http" || url.scheme == "https" || url.scheme == "mailto" {
                onOpenLink(.url(url))
            }
            return .cancel
        }

        /// `inkstead://open?path=...`, `inkstead://open?create=Name`, `inkstead://tag/a/b`.
        private func handleInternal(_ url: URL) {
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let items = components?.queryItems ?? []
            switch url.host() {
            case "open":
                if let path = items.first(where: { $0.name == "path" })?.value {
                    // A time link into a recording (AUD-02) keeps its moment.
                    if let anchor = items.first(where: { $0.name == "anchor" })?.value, anchor.hasPrefix("t="),
                       let link = WikiLink(source: "\(path)#\(anchor)") {
                        onOpenLink(.wiki(link))
                        return
                    }
                    onOpenPath(path)
                } else if let name = items.first(where: { $0.name == "create" })?.value,
                          let link = WikiLink(source: name) {
                    onOpenLink(.wiki(link))
                }
            case "tag":
                let tag = url.path(percentEncoded: false).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                if !tag.isEmpty { onOpenLink(.tag(tag)) }
            default:
                break
            }
        }
    }
}

/// The HTML page around the core's reading view body.
enum ReadingPage {
    static func document(body: String, colors: Tokens.Color, rightToLeft: Bool, bodyClass: String = "", lumen: Bool = false) -> String {
        """
        <!doctype html>
        <html dir="\(rightToLeft ? "rtl" : "ltr")">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src file: data:; font-src file:; style-src 'unsafe-inline' file:;">
        <link rel="stylesheet" href="katex/katex.min.css">
        <style>\(css(colors))\(ReadingRender.css(colors))\(lumen ? lumenCSS(colors) : "")</style>
        </head>
        <body class="\(bodyClass)"><article>\(autoDirection(body))</article></body>
        </html>
        """
    }

    /// Each block takes its direction from its own first strong letter (`dir="auto"`), and a block without one, as a
    /// line of only `#tags` whose chips are isolated, takes the page's: the app's direction on `<html dir>`. With
    /// `unicode-bidi: plaintext` such a line fell back to left to right in Arabic (design review of #1116). Code
    /// blocks keep their own `direction: ltr`; a tag in code is escaped text and is not touched.
    static func autoDirection(_ html: String) -> String {
        html.replacingOccurrences(of: #"<(p|li|h[1-6]|blockquote|td|th)(?=[\s>])(?![^>]*\bdir=)"#, with: "<$1 dir=\"auto\"",
                                  options: .regularExpression)
    }

    /// Lumen's reading type (board read/markdown `md-read`, LumenFlags.markdown): the reading face two points larger
    /// with looser lines, tighter headings, checked tasks struck through in the muted colour, tables and quotes as
    /// the board draws them. Added after the base sheet, so without the flag the page is as before.
    static func lumenCSS(_ colors: Tokens.Color) -> String {
        let muted = hex(colors.onSurfaceMuted), outline = hex(colors.outline), strong = hex(colors.outlineStrong)
        let sunken = hex(colors.surfaceSunken)
        return """
        body { font-size: \(Int(Tokens.TypeSize.mdBody) + 2)px; line-height: 1.7; }
        p, li { line-height: 1.7; }
        h1, h2 { font-weight: 700; letter-spacing: -0.3px; }
        li.task-list-item:has(> input:checked), li:has(> input[type=checkbox]:checked) {
            color: \(muted); text-decoration: line-through; text-decoration-thickness: 1.5px; }
        table { border-collapse: separate; border-spacing: 0; border-radius: 14px; overflow: hidden; box-shadow: inset 0 0 0 1px \(strong); }
        td, th { border: none; border-top: 1px solid \(outline); padding: 10px 14px; }
        th { background: \(sunken); color: \(muted); font: 600 13px -apple-system, system-ui, sans-serif; border-top: none; }
        blockquote { border-inline-start-color: \(strong); }
        """
    }

    static func css(_ colors: Tokens.Color) -> String {
        let text = hex(colors.onSurface), muted = hex(colors.onSurfaceMuted), accent = hex(colors.accent)
        let container = hex(colors.accentContainer), sunken = hex(colors.surfaceSunken), outline = hex(colors.outline)
        let raised = hex(colors.surfaceRaised)
        return fontFaces + """
        :root { color-scheme: light dark; }
        html { -webkit-text-size-adjust: 100%; }
        body { margin: 0; padding: 24px 24px 120px; background: transparent; color: \(text);
               font: \(Int(Tokens.TypeSize.mdBody))px/\(Int(Tokens.LineHeight.mdBody))px "Inkstead Text", ui-serif, Georgia, serif; }
        article { max-width: 720px; margin: 0 auto; }
        p, li, h1, h2, h3, h4, h5, h6, blockquote, td, th { text-align: start; }
        h1, h2, h3, h4 { font-weight: 600; letter-spacing: -0.2px; margin: 1.2em 0 0.4em; }
        h1 { font-size: \(Int(Tokens.TypeSize.mdH1))px; line-height: \(Int(Tokens.LineHeight.mdH1))px; }
        h2 { font-size: \(Int(Tokens.TypeSize.mdH2))px; line-height: \(Int(Tokens.LineHeight.mdH2))px; }
        h3 { font-size: \(Int(Tokens.TypeSize.mdH3))px; line-height: \(Int(Tokens.LineHeight.mdH3))px; }
        a { color: \(accent); text-decoration-color: \(accent)59; text-underline-offset: 4px; }
        a.unresolved { color: \(muted); text-decoration-style: dashed; }
        a.tag { display: inline-block; padding: 0 7px; border-radius: 6px; background: \(container); color: \(hex(colors.onAccentContainer));
                text-decoration: none; font: 500 15px/24px -apple-system, system-ui, sans-serif; unicode-bidi: isolate; }
        mark { background: \(hex(Tokens.Ink.hlYellow))73; color: inherit; border-radius: 2px; }
        code, pre { font-family: ui-monospace, "SF Mono", Menlo, monospace; font-size: \(Int(Tokens.TypeSize.code))px; }
        code { background: \(sunken); padding: 1px 4px; border-radius: 4px; }
        pre { background: \(sunken); padding: 12px 14px; border-radius: 10px; overflow-x: auto; direction: ltr; text-align: left; }
        pre code { background: none; padding: 0; }
        blockquote { margin: 0; padding: 4px 16px; border-inline-start: 3px solid \(outline); color: \(muted); }
        hr { border: none; border-top: 1px solid \(outline); margin: 24px 0; }
        ul, ol { padding-inline-start: 1.4em; }
        /* The box (1em), its margin (0.25em) and the space after it (about 0.25em) hang outside the text, so a wrapped
           line starts under the task's first word. */
        li.task-list-item, li:has(> input[type=checkbox]) { list-style: none; padding-inline-start: 1.5em; text-indent: -1.5em; }
        li.task-list-item > *, li:has(> input[type=checkbox]) > * { text-indent: 0; }
        input[type=checkbox] { -webkit-appearance: none; appearance: none; font-size: inherit; width: 1em; height: 1em; margin: 0;
               margin-inline-end: 0.25em; vertical-align: -0.12em; text-indent: 0; border: 1.5px solid \(hex(colors.outlineStrong));
               border-radius: 0.25em; background: transparent; }
        input[type=checkbox]:checked { border-color: \(accent); background: \(accent) url("\(checkmark(colors.onAccent))") center / 78% no-repeat; }
        table { border-collapse: collapse; margin: 12px 0; }
        td, th { border: 1px solid \(outline); padding: 6px 10px; }
        th { background: \(raised); }
        img { max-width: 100%; height: auto; border-radius: 6px; }
        .embed { display: block; padding: 10px 14px; border: 1px solid \(outline); border-radius: 10px; background: \(raised); }
        .math { font-style: italic; direction: ltr; unicode-bidi: isolate; }
        """
    }

    /// A task's tick on its box, drawn in `color`: the web view's own read-only checkbox is WebKit's disabled gray,
    /// pale blue on white once ticked (design review of #1116); the box is drawn in the tokens instead, the ticked
    /// one filled in the accent.
    static func checkmark(_ color: Color) -> String {
        let stroke = hex(color).replacingOccurrences(of: "#", with: "%23")
        return "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 16 16'>"
            + "<path d='M3.5 8.5l3 3 6-7' fill='none' stroke='\(stroke)' stroke-width='2.2' stroke-linecap='round' stroke-linejoin='round'/></svg>"
    }

    /// The reading font's files. The web view may only read the app's data
    /// container, not the bundle, so they are copied next to the page.
    static let fontFiles: [(file: String, weight: Int, italic: Bool)] = [
        ("InksteadText-Regular.ttf", 400, false),
        ("InksteadText-Italic.ttf", 400, true),
        ("InksteadText-SemiBold.ttf", 600, false),
        ("InksteadText-Bold.ttf", 700, false),
    ]

    static var fontFaces: String {
        fontFiles.map { face in
            "@font-face { font-family: \"Inkstead Text\"; font-weight: \(face.weight); font-style: \(face.italic ? "italic" : "normal"); src: url(\"\(face.file)\"); }\n"
        }.joined()
    }

    /// Copies the fonts into `folder`, replacing copies left by an older build.
    static func copyFonts(to folder: URL) {
        let files = FileManager.default
        for face in fontFiles {
            guard let source = Bundle.main.url(forResource: face.file, withExtension: nil) else { continue }
            let target = folder.appendingPathComponent(face.file)
            let size = { (url: URL) -> Int? in (try? files.attributesOfItem(atPath: url.path))?[.size] as? Int }
            if let copied = size(target), copied == size(source) { continue }
            try? files.removeItem(at: target)
            try? files.copyItem(at: source, to: target)
        }
    }

    /// `#rrggbb` for a token color in sRGB.
    static func hex(_ color: Color) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02x%02x%02x", byte(r), byte(g), byte(b))
    }
}
