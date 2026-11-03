import SwiftUI
import AppKit
import WebKit

/// Locally rendered Markdown and LaTeX. Its height participates in the outer
/// discussion scroll view; only wide formula/code/table content scrolls inside.
struct MathMessageView: View {
    let text: String
    var fontSize: CGFloat = 13
    var textColor: NSColor = NSColor(red: 0.16, green: 0.25, blue: 0.22, alpha: 1)
    @StateObject private var layout = MathMessageLayout()

    var body: some View {
        let ready = layout.renderedText == text
        ZStack(alignment: .topLeading) {
            MathWebContent(text: text, fontSize: fontSize, textColor: textColor, layout: layout)
                .frame(height: layout.height)
                .opacity(ready ? 1 : 0)
                .accessibilityHidden(!ready)
            // Saved replies remain readable while WebKit starts or recovers.
            if !ready {
                Text(verbatim: text).font(.system(size: fontSize)).lineSpacing(4)
                    .foregroundStyle(Color(nsColor: textColor)).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private final class MathMessageLayout: ObservableObject {
    @Published var height: CGFloat = 22
    @Published var renderedText: String?
}

private struct MathWebContent: NSViewRepresentable {
    let text: String
    let fontSize: CGFloat
    let textColor: NSColor
    let layout: MathMessageLayout

    func makeCoordinator() -> MathMessageCoordinator {
        MathMessageCoordinator.acquire(text: text, onReady: { layout.renderedText = $0 }, onHeight: { value in
            if abs(layout.height - value) >= 1 { layout.height = value }
        })
    }
    func makeNSView(context: Context) -> WKWebView {
        context.coordinator.makeWebView()
    }
    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.update(text: text, fontSize: fontSize, textColor: textColor)
    }
    static func dismantleNSView(_ webView: WKWebView, coordinator: MathMessageCoordinator) {
        coordinator.recycle()
    }
}

@MainActor
final class MathMessageCoordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    private static let dataStore = WKWebsiteDataStore.nonPersistent()
    private static var idle: [MathMessageCoordinator] = []
    private static let cacheLimit = 4
    private var webView: WKWebView?
    private var navigation: WKNavigation?
    private var onHeight: (CGFloat) -> Void
    private var onReady: (String?) -> Void
    private let resources: URL?
    private let timeoutInterval: TimeInterval
    private var timeout: DispatchWorkItem?
    private var loaded = false
    private var active = true
    private var rendering = false
    private var needsPresentation = true
    private var generation = 0
    private var revision = 0
    private var retries = 0
    private var renderedText: String?
    private var measuredHeight: CGFloat = 22
    private var currentText = ""
    private var currentSize: CGFloat = 13
    private var currentColor = "#294039"
    private var hasContent = false

    init(resources: URL? = Bundle.main.resourceURL?.appendingPathComponent("MathRenderer", isDirectory: true),
         timeoutInterval: TimeInterval = 5, onReady: @escaping (String?) -> Void = { _ in },
         onHeight: @escaping (CGFloat) -> Void) {
        self.resources = resources
        self.timeoutInterval = timeoutInterval
        self.onReady = onReady
        self.onHeight = onHeight
    }

    static func acquire(text: String, onReady: @escaping (String?) -> Void,
                        onHeight: @escaping (CGFloat) -> Void) -> MathMessageCoordinator {
        // Only detached views are reused, so separate windows never share a view.
        guard !idle.isEmpty else { return MathMessageCoordinator(onReady: onReady, onHeight: onHeight) }
        let index = idle.lastIndex(where: { $0.currentText == text }) ?? idle.count - 1
        let renderer = idle.remove(at: index)
        renderer.active = true
        renderer.needsPresentation = true
        renderer.onReady = onReady
        renderer.onHeight = onHeight
        return renderer
    }

    func recycle() {
        guard active else { return }
        active = false
        generation += 1
        timeout?.cancel(); timeout = nil
        onReady = { _ in }; onHeight = { _ in }
        if loaded && !rendering && renderedText == currentText {
            Self.idle.append(self)
            if Self.idle.count > Self.cacheLimit { Self.idle.removeFirst().dispose() }
        } else { dispose() }
    }

    static func clearCache() {
        let cached = idle
        idle.removeAll()
        for renderer in cached { renderer.dispose() }
    }

    func dispose() {
        Self.idle.removeAll { $0 === self }
        active = false
        generation += 1
        timeout?.cancel(); timeout = nil
        webView?.stopLoading()
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "marginHeight")
        webView?.navigationDelegate = nil
        webView = nil
        navigation = nil
        onReady = { _ in }; onHeight = { _ in }
    }

    func makeWebView() -> WKWebView {
        if let webView { return webView }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = Self.dataStore
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.userContentController.add(self, name: "marginHeight")
        let view = MathBubbleWebView(frame: .zero, configuration: configuration)
        view.setValue(false, forKey: "drawsBackground")
        view.navigationDelegate = self
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        webView = view
        loadRenderer()
        return view
    }

    private func loadRenderer() {
        generation += 1
        loaded = false
        rendering = false
        renderedText = nil
        publish()
        guard let resources, let webView else { return }
        navigation = webView.loadFileURL(resources.appendingPathComponent("index.html"), allowingReadAccessTo: resources)
        scheduleTimeout()
    }

    func update(text: String, fontSize: CGFloat, textColor: NSColor) {
        let rgb = textColor.usingColorSpace(.sRGB) ?? textColor
        let hex = String(format: "#%02X%02X%02X", Int(round(rgb.redComponent * 255)), Int(round(rgb.greenComponent * 255)), Int(round(rgb.blueComponent * 255)))
        guard needsPresentation || !hasContent || currentText != text || currentSize != fontSize || currentColor != hex else { return }
        needsPresentation = false
        revision += 1
        if currentText != text { renderedText = nil }
        hasContent = true
        currentText = text
        currentSize = fontSize
        currentColor = hex
        publish()
        render()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard active, navigation === self.navigation else { return }
        loaded = true
        timeout?.cancel(); timeout = nil
        render()
    }

    private func render() {
        guard active, loaded, hasContent, !rendering, let webView else { return }
        rendering = true
        let expectedGeneration = generation, expectedRevision = revision
        scheduleTimeout()
        // Structured arguments keep reply text out of executable JavaScript.
        webView.callAsyncJavaScript("return window.MarginMath.render(text, fontSize, color);",
                                   arguments: ["text": currentText, "fontSize": currentSize, "color": currentColor],
                                   in: nil, in: .page) { [weak self] result in
            guard let self, self.active, self.generation == expectedGeneration else { return }
            self.rendering = false
            if self.revision != expectedRevision { self.render(); return }
            guard case .success(let result) = result, let height = result as? NSNumber,
                  self.acceptHeight(height.doubleValue) else { self.recover(); return }
            self.timeout?.cancel(); self.timeout = nil
            self.retries = 0
            self.renderedText = self.currentText
            self.publish()
        }
    }

    private func scheduleTimeout() {
        timeout?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.recover() }
        timeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + timeoutInterval, execute: work)
    }

    private func recover() {
        guard active else { return }
        timeout?.cancel(); timeout = nil
        generation += 1
        loaded = false
        rendering = false
        renderedText = nil
        publish()
        navigation = nil
        webView?.stopLoading()
        // Bound retries; the native text stays available even if WebKit is stuck.
        guard retries < 1 else { return }
        retries += 1
        loadRenderer()
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if active { recover() }
        else { dispose() }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        guard navigation === self.navigation else { return }
        if (error as? URLError)?.code != .cancelled { recover() }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        guard navigation === self.navigation else { return }
        if (error as? URLError)?.code != .cancelled { recover() }
    }

    private func acceptHeight(_ value: Double) -> Bool {
        guard value.isFinite, value >= 0, value < 2_000_000 else { return false }
        measuredHeight = max(1, CGFloat(value))
        return true
    }

    private func publish() {
        let expectedGeneration = generation, expectedRevision = revision
        // Defer callbacks beyond SwiftUI's representable update/layout pass.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.active, self.generation == expectedGeneration, self.revision == expectedRevision else { return }
            self.onHeight(self.measuredHeight)
            self.onReady(self.renderedText)
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "marginHeight", message.frameInfo.isMainFrame,
              let number = message.body as? NSNumber else { return }
        guard active, acceptHeight(number.doubleValue) else { return }
        publish()
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
        if navigationAction.navigationType == .linkActivated {
            if ["https", "http", "mailto"].contains(url.scheme?.lowercased() ?? "") {
                NSWorkspace.shared.open(url)
            }
            decisionHandler(.cancel)
            return
        }
        if url.isFileURL, let resources,
           url.standardizedFileURL == resources.appendingPathComponent("index.html").standardizedFileURL {
            decisionHandler(.allow)
        } else { decisionHandler(.cancel) }
    }
}

private final class MathBubbleWebView: WKWebView {
    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric) }

    override func scrollWheel(with event: NSEvent) {
        // The reply participates in the discussion's vertical scrolling. Keep
        // horizontal trackpad events available for long display formulas.
        if abs(event.scrollingDeltaY) >= abs(event.scrollingDeltaX), let outer = enclosingScrollView {
            outer.scrollWheel(with: event)
        } else { super.scrollWheel(with: event) }
    }
}
