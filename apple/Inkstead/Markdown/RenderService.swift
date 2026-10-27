// SPDX-License-Identifier: GPL-3.0-or-later

import CryptoKit
import UIKit
import WebKit

/// What the render service made of a formula or a diagram.
struct RenderOutput: Sendable, Equatable {
    /// KaTeX HTML with MathML, or Mermaid SVG.
    var markup: String
    /// The error KaTeX or Mermaid reported; `markup` is then empty.
    var error: String?

    var isValid: Bool { error == nil && !markup.isEmpty }
}

/// Cache keys: a hash of what was drawn, its size and the theme (Q-MD-3).
enum RenderKey {
    static func make(kind: String, source: String, size: CGFloat, dark: Bool, extra: String = "") -> String {
        let input = "\(kind)\u{1F}\(source)\u{1F}\(Int(size.rounded()))\u{1F}\(dark ? "dark" : "light")\u{1F}\(extra)"
        let digest = SHA256.hash(data: Data(input.utf8))
        return kind + "-" + digest.prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    /// The core's key when the library has one, so the live view, the reading
    /// view and slides share cache entries; otherwise a local hash.
    static func make(kind: String, source: String, display: Bool, dark: Bool, library: LibraryBackend) -> String {
        let coreKind = kind == "mermaid" ? "mermaid" : (display ? "display" : "inline")
        if let key = library.knowledge?.renderKey(kind: coreKind, source: source, theme: dark ? "dark" : "light"), !key.isEmpty {
            return key
        }
        let size = kind == "math" ? Tokens.TypeSize.mdBody : 0
        return make(kind: kind, source: source, size: size, dark: dark, extra: display ? "display" : "")
    }
}

/// The one render service of the app (Q-MD-3): a hidden WKWebView with the
/// bundled KaTeX and Mermaid from `tools/render-service`. It never touches
/// the network (every http and https request is blocked, and Mermaid runs
/// with `securityLevel: 'strict'`). Results go into the library's render
/// cache, so the reading view and slides inline them without JavaScript.
@MainActor
final class RenderService: NSObject, WKNavigationDelegate {
    static let shared = RenderService()

    /// The folder the build copies `tools/render-service` into.
    static let bundleFolder = "render-service"

    private var webView: WKWebView?
    private var isReady = false
    private var isLoading = false
    private var waiters: [CheckedContinuation<Bool, Never>] = []
    private let images = NSCache<NSString, UIImage>()
    /// Renders run one at a time; the web view has one page.
    private var queue: Task<Void, Never>?

    /// True when the KaTeX and Mermaid files are in the app bundle.
    static var hasAssets: Bool {
        Bundle.main.url(forResource: "render", withExtension: "html", subdirectory: bundleFolder) != nil
    }

    // MARK: Rendering

    /// KaTeX HTML for a formula. `macros` is the library's JSON macro table.
    func math(_ source: String, display: Bool, macros: String) async -> RenderOutput {
        await run([
            "kind": "math", "source": MathCompat.rewrite(source), "display": display, "macros": macros,
        ], timeout: 3)
    }

    /// Mermaid SVG for a diagram in the app's light or dark theme.
    func mermaid(_ source: String, dark: Bool) async -> RenderOutput {
        await run(["kind": "mermaid", "source": source, "dark": dark], timeout: 5)
    }

    /// A bitmap of KaTeX HTML at `fontSize` in `color`, for the live view.
    func mathImage(html: String, fontSize: CGFloat, color: UIColor, display: Bool, key: String) async -> UIImage? {
        let cacheKey = "\(key)@\(fontSize)" as NSString
        if let image = images.object(forKey: cacheKey) { return image }
        // One snapshot at a time: the page has one snapshot box, and two
        // formulas drawn at once would both get the last one's picture.
        return await serialized { [self] in
            if let image = images.object(forKey: cacheKey) { return image }
            return await drawMath(html: html, fontSize: fontSize, color: color, cacheKey: cacheKey)
        }
    }

    private var snapshotTail: Task<Void, Never>?

    private func serialized(_ work: @escaping @MainActor () async -> UIImage?) async -> UIImage? {
        let previous = snapshotTail
        let task = Task { @MainActor in
            await previous?.value
            return await work()
        }
        snapshotTail = Task { _ = await task.value }
        return await task.value
    }

    private func drawMath(html: String, fontSize: CGFloat, color: UIColor, cacheKey: NSString) async -> UIImage? {
        guard await ensureReady(), let webView else { return nil }
        let script = """
        let box = document.getElementById('inkstead-snapshot');
        if (!box) { box = document.createElement('div'); box.id = 'inkstead-snapshot'; document.body.appendChild(box); }
        box.style.cssText = 'position:absolute;left:0;top:0;padding:2px 3px;display:inline-block;white-space:nowrap;background:transparent;'
            + 'font-size:' + size + 'px;color:' + color + ';direction:ltr;';
        box.innerHTML = html;
        // KaTeX's fonts load on first use; measuring before they are in
        // gives the fallback font's smaller box and a cropped picture.
        void box.offsetHeight;
        if (document.fonts && document.fonts.ready) { await document.fonts.ready; }
        await new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)));
        const rect = box.getBoundingClientRect();
        return [Math.ceil(rect.width), Math.ceil(rect.height)];
        """
        guard let result = try? await webView.callAsyncJavaScript(
            script, arguments: ["html": html, "size": fontSize, "color": Self.css(color)], contentWorld: .page
        ) as? [Any], result.count == 2,
            let width = (result[0] as? NSNumber)?.doubleValue, let height = (result[1] as? NSNumber)?.doubleValue,
            width > 0, height > 0 else { return nil }
        let image = await snapshot(CGRect(x: 0, y: 0, width: width, height: height))
        if let image { images.setObject(image, forKey: cacheKey) }
        return image
    }

    /// A bitmap of Mermaid SVG fitted to `width`, through the core's resvg
    /// (MD-14), or the web view when the core is not linked.
    func diagramImage(svg: String, width: CGFloat, key: String) async -> UIImage? {
        let scale = UITraitCollection.current.displayScale
        let cacheKey = "\(key)@\(Int(width))" as NSString
        if let image = images.object(forKey: cacheKey) { return image }
        let natural = Self.svgSize(svg) ?? CGSize(width: width, height: width * 0.6)
        let fit = natural.width > 0 ? min(1, width / natural.width) : 1
        let pixels = Float(fit * scale)
        let png = await Task.detached(priority: .userInitiated) { KnowledgeCore.svgToPNG(svg, scale: pixels) }.value
        var image = png.flatMap { UIImage(data: $0, scale: scale) }
        if image == nil, await ensureReady(), let webView {
            let script = """
            let box = document.getElementById('inkstead-snapshot');
            if (!box) { box = document.createElement('div'); box.id = 'inkstead-snapshot'; document.body.appendChild(box); }
            box.style.cssText = 'position:absolute;left:0;top:0;display:inline-block;background:transparent;width:' + width + 'px';
            box.innerHTML = svg;
            const el = box.querySelector('svg');
            if (el) { el.style.maxWidth = '100%'; el.style.height = 'auto'; }
            await new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)));
            const rect = box.getBoundingClientRect();
            return [Math.ceil(rect.width), Math.ceil(rect.height)];
            """
            if let result = try? await webView.callAsyncJavaScript(
                script, arguments: ["svg": svg, "width": natural.width * fit], contentWorld: .page
            ) as? [Any], result.count == 2,
                let w = (result[0] as? NSNumber)?.doubleValue, let h = (result[1] as? NSNumber)?.doubleValue, w > 0, h > 0 {
                image = await snapshot(CGRect(x: 0, y: 0, width: w, height: h))
            }
        }
        if let image { images.setObject(image, forKey: cacheKey) }
        return image
    }

    /// The `width` and `height` (or viewBox) of an SVG's root element.
    static func svgSize(_ svg: String) -> CGSize? {
        guard let open = svg.range(of: "<svg"), let close = svg[open.upperBound...].firstIndex(of: ">") else { return nil }
        let tag = String(svg[open.upperBound..<close])
        func number(_ name: String) -> CGFloat? {
            guard let regex = try? NSRegularExpression(pattern: "\\b\(name)=\"([0-9.]+)(px)?\""),
                  let m = regex.firstMatch(in: tag, range: NSRange(location: 0, length: (tag as NSString).length)) else { return nil }
            return Double((tag as NSString).substring(with: m.range(at: 1))).map { CGFloat($0) }
        }
        if let w = number("width"), let h = number("height") { return CGSize(width: w, height: h) }
        if let regex = try? NSRegularExpression(pattern: "viewBox=\"([-0-9. ]+)\""),
           let m = regex.firstMatch(in: tag, range: NSRange(location: 0, length: (tag as NSString).length)) {
            let parts = (tag as NSString).substring(with: m.range(at: 1)).split(separator: " ").compactMap { Double($0) }
            if parts.count == 4 { return CGSize(width: parts[2], height: parts[3]) }
        }
        return nil
    }

    // MARK: The web view

    private func run(_ request: [String: Any], timeout: Double) async -> RenderOutput {
        guard await ensureReady(), let webView else {
            return RenderOutput(markup: "", error: KL.tr("Formulas and diagrams can't be drawn in this build."))
        }
        // The page's own entry point when render.js has one, else KaTeX and
        // Mermaid directly. Either way nothing leaves the page.
        let script = """
        if (window.inkRender && typeof window.inkRender.render === 'function') {
            const job = { kind: request.kind === 'mermaid' ? 'mermaid' : (request.display ? 'display' : 'inline'),
                source: request.source, theme: request.dark ? 'dark' : 'light', macros: request.macros || '{}' };
            const out = (await window.inkRender.render([job]))[0] || {};
            if (!out.ok) { return { error: String(out.error || 'render failed') }; }
            return request.kind === 'mermaid' ? { svg: out.output } : { html: out.output };
        }
        if (request.kind === 'math') {
            let macros = {};
            try { macros = JSON.parse(request.macros || '{}'); } catch (e) {}
            try {
                return { html: katex.renderToString(request.source, { displayMode: request.display, throwOnError: true,
                    output: 'htmlAndMathml', macros: macros, trust: false, strict: 'ignore' }) };
            } catch (e) { return { error: String(e.message || e) }; }
        }
        if (request.kind === 'mermaid') {
            try {
                mermaid.initialize({ startOnLoad: false, securityLevel: 'strict', theme: request.dark ? 'dark' : 'default',
                    htmlLabels: false, flowchart: { htmlLabels: false } });
                const { svg } = await mermaid.render('inkstead-' + Date.now(), request.source);
                return { svg: svg };
            } catch (e) { return { error: String(e.message || e) }; }
        }
        return { error: 'unknown kind' };
        """
        let once = Once()
        return await withCheckedContinuation { (continuation: CheckedContinuation<RenderOutput, Never>) in
            Task { @MainActor in
                let output: RenderOutput
                do {
                    let value = try await webView.callAsyncJavaScript(script, arguments: ["request": request], contentWorld: .page)
                    if let result = value as? [String: Any] {
                        if let error = result["error"] as? String {
                            output = RenderOutput(markup: "", error: error)
                        } else {
                            let markup = (result["html"] as? String) ?? (result["svg"] as? String) ?? ""
                            output = RenderOutput(markup: markup, error: markup.isEmpty ? "empty" : nil)
                        }
                    } else {
                        output = RenderOutput(markup: "", error: "no result")
                    }
                } catch {
                    output = RenderOutput(markup: "", error: error.localizedDescription)
                }
                if once.claim() { continuation.resume(returning: output) }
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(timeout))
                guard once.claim() else { return }
                // A runaway diagram keeps the page busy; the next render starts a fresh one.
                self.reset()
                continuation.resume(returning: RenderOutput(markup: "", error: KL.tr("Diagram too large to render")))
            }
        }
    }

    /// Lets the first of two racing tasks through.
    private final class Once {
        private var done = false
        func claim() -> Bool {
            if done { return false }
            done = true
            return true
        }
    }

    private func ensureReady() async -> Bool {
        if isReady { return true }
        guard Self.hasAssets else { return false }
        return await withCheckedContinuation { continuation in
            waiters.append(continuation)
            if !isLoading { load() }
        }
    }

    private func load() {
        isLoading = true
        Task { @MainActor in
            guard let page = Bundle.main.url(forResource: "render", withExtension: "html", subdirectory: Self.bundleFolder) else {
                finish(false)
                return
            }
            let configuration = WKWebViewConfiguration()
            configuration.defaultWebpagePreferences.allowsContentJavaScript = true
            configuration.websiteDataStore = .nonPersistent()
            // The page comes from an app origin, not file://, so its policy
            // ('self') covers exactly the bundled scripts, styles and fonts.
            configuration.setURLSchemeHandler(
                RenderSchemeHandler(root: page.deletingLastPathComponent()), forURLScheme: RenderSchemeHandler.scheme
            )
            if let rules = await Self.blockNetwork() { configuration.userContentController.add(rules) }
            let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 1200, height: 900), configuration: configuration)
            view.isOpaque = false
            view.backgroundColor = .clear
            view.scrollView.backgroundColor = .clear
            // No safe-area inset: snapshots take page coordinates, and an
            // inset (the phone's status bar) would shift and crop them.
            view.scrollView.contentInsetAdjustmentBehavior = .never
            view.navigationDelegate = self
            view.isUserInteractionEnabled = false
            view.accessibilityElementsHidden = true
            // Snapshots need a view in a window. It sits under everything,
            // almost transparent, and takes no touches.
            view.alpha = 0.011
            Self.hostWindow()?.insertSubview(view, at: 0)
            webView = view
            view.load(URLRequest(url: RenderSchemeHandler.pageURL))
        }
    }

    private func finish(_ ok: Bool) {
        isReady = ok
        isLoading = false
        let waiting = waiters
        waiters = []
        waiting.forEach { $0.resume(returning: ok) }
    }

    private func reset() {
        webView?.removeFromSuperview()
        webView = nil
        isReady = false
        isLoading = false
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        finish(true)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish(false)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finish(false)
    }

    /// Only the bundled page itself may load; links never navigate.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url, url.scheme == RenderSchemeHandler.scheme else { return .cancel }
        return .allow
    }

    private func snapshot(_ rect: CGRect) async -> UIImage? {
        guard let webView else { return nil }
        let configuration = WKSnapshotConfiguration()
        configuration.rect = rect
        configuration.afterScreenUpdates = true
        // The snapshot carries the view's own alpha; it sits under the
        // app's opaque views, so full alpha for the capture stays unseen.
        let alpha = webView.alpha
        webView.alpha = 1
        defer { webView.alpha = alpha }
        return try? await webView.takeSnapshot(configuration: configuration)
    }

    private static func hostWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let main = scenes.first { $0.session.role == .windowApplication } ?? scenes.first
        return main?.windows.first { $0.isKeyWindow } ?? main?.windows.first
    }

    /// A content rule list that blocks every web request.
    private static func blockNetwork() async -> WKContentRuleList? {
        let rules = """
        [{"trigger":{"url-filter":"^(https?|wss?|ftp)://.*"},"action":{"type":"block"}}]
        """
        return try? await WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "inkstead.render.offline", encodedContentRuleList: rules)
    }

    static func css(_ color: UIColor) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "rgba(%d,%d,%d,%.3f)", Int(r * 255), Int(g * 255), Int(b * 255), a)
    }
}

/// Serves the bundled `render-service` folder as `inkstead-render://app/...`
/// to the render service's web view. Same files as `tools/render-service`;
/// anything outside the folder, or missing, fails.
final class RenderSchemeHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "inkstead-render"
    static let pageURL = URL(string: "inkstead-render://app/render.html")!

    private let root: URL

    init(root: URL) {
        self.root = root.standardizedFileURL
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }
        let relative = url.path.hasPrefix("/") ? String(url.path.dropFirst()) : url.path
        let file = root.appendingPathComponent(relative).standardizedFileURL
        guard !relative.isEmpty, file.path.hasPrefix(root.path + "/"), let data = try? Data(contentsOf: file),
              let response = HTTPURLResponse(
                  url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                  headerFields: ["Content-Type": Self.mimeType(file.pathExtension), "Content-Length": String(data.count)]
              ) else {
            urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}

    static func mimeType(_ ext: String) -> String {
        switch ext.lowercased() {
        case "html": return "text/html; charset=utf-8"
        case "js": return "text/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json": return "application/json"
        case "svg": return "image/svg+xml"
        case "woff2": return "font/woff2"
        case "woff": return "font/woff"
        case "ttf": return "font/ttf"
        default: return "application/octet-stream"
        }
    }
}

/// Simple MathJax-only commands rewritten before KaTeX sees them (MD-13).
enum MathCompat {
    static func rewrite(_ source: String) -> String {
        var text = source
        // \require{...} loads MathJax extensions; KaTeX has what it has.
        text = text.replacingOccurrences(of: #"\\require\{[^}]*\}"#, with: "", options: .regularExpression)
        let swaps = [
            (#"\\bbox\[[^\]]*\]"#, "\\\\boxed"), (#"\\mathbfit\b"#, "\\\\boldsymbol"), (#"\\Bbb\b"#, "\\\\mathbb"),
        ]
        for (pattern, replacement) in swaps {
            text = text.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Looks up and fills the render cache for one library.
@MainActor
enum RenderCache {
    /// The cached KaTeX HTML or Mermaid SVG, rendering and storing it when missing.
    static func output(kind: String, source: String, display: Bool, dark: Bool, library: LibraryBackend, key: String? = nil) async -> RenderOutput {
        let knowledge = library.knowledge
        let key = key ?? RenderKey.make(kind: kind, source: source, display: display, dark: dark, library: library)
        if let cached = knowledge?.renderCacheGet(key), !cached.isEmpty {
            return RenderOutput(markup: cached, error: nil)
        }
        let output: RenderOutput
        if kind == "math" {
            output = await RenderService.shared.math(source, display: display, macros: knowledge?.katexMacros() ?? "{}")
        } else {
            output = await RenderService.shared.mermaid(source, dark: dark)
        }
        if output.isValid { knowledge?.renderCachePut(key, value: output.markup) }
        return output
    }
}
