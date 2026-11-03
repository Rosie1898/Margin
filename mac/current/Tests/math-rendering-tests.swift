import AppKit
import WebKit
import Foundation

private struct MathFailure: Error, CustomStringConvertible { let description: String }
private func check(_ condition: Bool, _ message: String) throws {
    if !condition { throw MathFailure(description: message) }
}

@main
struct MathRenderingTests {
    @MainActor static var timings = ""
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        // Independent of the main actor and JavaScript completion callbacks.
        // A stalled WebKit process must still produce a bounded test result.
        let resultURL = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("result.txt")
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 60) {
            let message = "FAIL offline math: WebKit test exceeded 60 seconds; see progress.txt"
            try? message.write(to: resultURL, atomically: true, encoding: .utf8)
            exit(1)
        }
        Task { @MainActor in
            do {
                try await run()
                finish("PASS offline math: formulas, Markdown safety, local fonts, sizing, reply reuse, latest-content delivery, process recovery and bounded timeout. \(timings)", status: 0)
            } catch { finish("FAIL offline math: \(error)", status: 1) }
        }
        app.run()
    }

    @MainActor static func finish(_ message: String, status: Int32) -> Never {
        let result = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("result.txt")
        try? message.write(to: result, atomically: true, encoding: .utf8)
        print(message)
        exit(status)
    }

    @MainActor static func stage(_ message: String) {
        let url = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("progress.txt")
        let line = "\(Date()): \(message)\n"
        if let handle = try? FileHandle(forWritingTo: url) {
            _ = try? handle.seekToEnd(); try? handle.write(contentsOf: Data(line.utf8)); try? handle.close()
        } else { try? line.write(to: url, atomically: true, encoding: .utf8) }
    }

    @MainActor static func run() async throws {
        stage("creating WebKit view")
        var measuredHeight: CGFloat = 0
        let coordinator = MathMessageCoordinator { measuredHeight = $0 }
        let web = coordinator.makeWebView()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 200), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = web
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        for _ in 0..<150 {
            if (try? await web.evaluateJavaScript("typeof window.MarginMath")) as? String == "object" { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        try check((try? await web.evaluateJavaScript("typeof window.MarginMath")) as? String == "object", "Offline renderer did not load")

        func render(_ text: String) async throws {
            _ = try await web.callAsyncJavaScript("return window.MarginMath.render(text, 13, '#294039');", arguments: ["text": text], in: nil, contentWorld: .page)
            try await Task.sleep(for: .milliseconds(100))
        }
        func count(_ selector: String) async throws -> Int {
            (try await web.callAsyncJavaScript("return document.querySelectorAll(selector).length;", arguments:["selector":selector], in:nil, contentWorld:.page)) as? Int ?? -1
        }
        func bodyText() async throws -> String {
            try await web.evaluateJavaScript("document.getElementById('message').textContent") as? String ?? ""
        }

        stage("renderer loaded; checking delimiters")
        let theta = #"\theta^v_{fjt}=\frac{\partial Q_{fjt}}{\partial V^v_{fjt}}\frac{V^v_{fjt}}{Q_{fjt}}=\frac{\partial\ln Q_{fjt}}{\partial\ln V^v_{fjt}},"#
        for formula in ["\\[\n\(theta)\n\\]", "$$\n\(theta)\n$$", "[\n\(theta)\n]"] {
            try await render(formula)
            try check(try await count(".katex") == 1, "Expected one rendered formula: \(formula)")
            try check(try await count(".katex-error") == 0, "Economics derivative formula failed to compile")
            try check(try await count("math") == 1, "Accessible MathML missing")
        }
        stage("checking full replies and Markdown container boundaries")
        let multilineTheta = #"\theta^v_{fjt}"# + "\n=\n" +
            #"\frac{\partial Q_{fjt}}{\partial V^v_{fjt}}"# + "\n" +
            #"\frac{V^v_{fjt}}{Q_{fjt}}"# + "\n=\n" +
            #"\frac{\partial \ln Q_{fjt}}{\partial \ln V^v_{fjt}},"#
        for delimiters in [("[", "]"), ("\\[", "\\]"), ("$$", "$$")] {
            let equation = delimiters.0 + "\n" + multilineTheta + "\n" + delimiters.1
            let following = "它表示投入增加 1% 时，产出变化的百分比。行内形式为 $d\\ln Q/d\\ln V$。"
            let completeReply = "这里的生产弹性可以写为：\n" + equation + "\n" + following
            let examples = [
                completeReply,
                "- A list item:\n" + equation + "\n" + following,
                "- A list item:\n" + equation.split(separator: "\n", omittingEmptySubsequences: false).map { "  " + $0 }.joined(separator: "\n") + "\n  " + following,
                completeReply.split(separator: "\n", omittingEmptySubsequences: false).map { "> " + $0 }.joined(separator: "\n")
            ]
            for reply in examples {
                try await render(reply)
                try check(try await count(".katex") == 2, "A complete reply must render display and inline math without surrounding blank lines: \(reply)")
                try check(try await count(".katex-error") == 0, "Formula in prose/list/quote failed")
                try check(try await count("h1, h2") == 0, "Formula equals signs must not become Markdown headings")
                try check(try await bodyText().contains("它表示投入增加 1%"), "Following prose must remain visible")
            }
        }
        try await render("Ordinary heading\n===\n\nA paragraph.\n\nSecond heading\n---")
        try check(try await count("h1, h2") == 2, "Real Setext headings must still render normally")

        try await render(#"Inline \(x_i^2\), $\alpha+\beta$, and **important** text."#)
        try check(try await count(".katex") == 2, "Inline math delimiters failed")
        try check(try await count("strong") == 1, "Markdown emphasis failed")

        stage("checking code and currency")
        try await render("`$x$`\n\n```tex\n\\[x^2\\]\n```\n\n[\nordinary text\n]\n\nThe prices are $5 and $10.")
        try check(try await count(".katex") == 0, "Code/currency/plain brackets must remain literal text")
        try check(try await bodyText().contains("$5 and $10"), "Currency text changed")
        try check(try await count("code") == 2, "Code spans and blocks must be preserved")
        let sharedFont = try await web.evaluateJavaScript("getComputedStyle(document.querySelector('code')).fontFamily === getComputedStyle(document.body).fontFamily") as? Bool
        try check(sharedFont == true, "Ordinary code and prose must share the selected system sans-serif family")

        stage("checking untrusted markup and links")
        try await render(#"<script>window.pwned=true</script><img src='https://example.invalid/track' onerror='window.pwned=true'> [unsafe](javascript:alert(1)) ![sample](https://example.invalid/image.png) $\href{javascript:alert(1)}{x}$ $\includegraphics{https://example.invalid/track}$"#)
        try check(try await count("#message script, #message img, #message iframe") == 0, "Untrusted active elements entered message DOM")
        try check((try await web.evaluateJavaScript("typeof window.pwned")) as? String == "undefined", "Message script executed")
        try check(try await count("#message a") == 0, "Unsafe links entered message DOM")
        let external = try await web.evaluateJavaScript("performance.getEntriesByType('resource').filter(e => /^https?:/.test(e.name)).length") as? Int
        try check(external == 0, "Renderer attempted an external resource request")
        try await render("[Source](https://example.com/paper)\n\n- first\n- second\n\n| A | B |\n| - | - |\n| 1 | 2 |")
        let markdownCounts = try await [count("a"), count("li"), count("table")]
        try check(markdownCounts == [1, 2, 1], "Markdown links/lists/tables failed")

        stage("checking invalid and wide formulas")
        try await render("$$\\frac{1}{$$")
        try check(try await count(".katex-error") == 1, "Invalid LaTeX should remain visible as source")
        try await render("$$" + Array(repeating: "x_i+y_i", count: 40).joined(separator: "+") + "$$")
        let wide = try await web.evaluateJavaScript("(() => {let x=document.querySelector('.math-display'); return x.scrollWidth > x.clientWidth && getComputedStyle(x).overflowX === 'auto';})()") as? Bool
        try check(wide == true, "Wide formulas must scroll horizontally within the bubble")
        let fonts = try await web.evaluateJavaScript("Array.from(document.fonts).some(f => f.family.includes('KaTeX') && f.status === 'loaded')") as? Bool
        try check(fonts == true, "Bundled KaTeX fonts did not load")
        stage("checking height expansion and shrinkage")
        try await render(String(repeating: "A long reply wraps naturally inside its discussion bubble. ", count: 40))
        let longHeight = measuredHeight
        try check(longHeight > 200, "Reply height must expand beyond the WebView viewport")
        try await render("Short reply.")
        try check(measuredHeight < longHeight && measuredHeight > 10, "Reply height must shrink when content collapses")
        let overflow = try await web.evaluateJavaScript("getComputedStyle(document.documentElement).overflowY") as? String
        try check(overflow == "hidden", "Web document must not create a second vertical scrollbar")
        coordinator.dispose()
        try await checkLifecycle(window: window)
        stage("all checks passed")
        withExtendedLifetime(coordinator) {}
    }

    @MainActor static func checkLifecycle(window: NSWindow) async throws {
        MathMessageCoordinator.clearCache()
        defer { MathMessageCoordinator.clearCache() }
        var ready: String?
        var height: CGFloat = 0
        var deliveries: [String] = []
        let coordinator = MathMessageCoordinator(timeoutInterval: 2, onReady: {
            ready = $0
            if let text = $0 { deliveries.append(text) }
        }, onHeight: { height = $0 })
        let web = coordinator.makeWebView()
        defer { coordinator.dispose() }
        window.contentView = web

        func waitFor(_ label: String, _ predicate: () -> Bool) async throws {
            for _ in 0..<300 {
                if predicate() { return }
                try await Task.sleep(for: .milliseconds(20))
            }
            throw MathFailure(description: "Timed out waiting for \(label)")
        }
        let first = "Saved reply with \\(x_i^2\\). " + String(repeating: "Readable history. ", count: 50)
        stage("checking native readiness and cold rendering")
        let coldStart = Date()
        coordinator.update(text: first, fontSize: 13, textColor: .black)
        try check(ready == nil, "A cold renderer must leave the native text visible")
        try await waitFor("cold reply") { ready == first }
        let coldDuration = Date().timeIntervalSince(coldStart)
        try check(height > 100, "Ready content must already have its measured height")

        stage("checking rapid updates and style reuse")
        // Delay completion so a newer reply arrives while an older render is running.
        _ = try await web.evaluateJavaScript("window.savedRender = MarginMath.render; MarginMath.render = (...args) => new Promise(resolve => setTimeout(() => resolve(savedRender(...args)), 80)); true")
        coordinator.update(text: "Obsolete reply", fontSize: 13, textColor: .black)
        let latest = #"Latest reply with \(\alpha+\beta\)."#
        coordinator.update(text: latest, fontSize: 13, textColor: .black)
        try await waitFor("latest reply") { ready == latest }
        try check(!deliveries.contains("Obsolete reply"), "An outdated completion must never replace the current reply")
        _ = try await web.evaluateJavaScript("MarginMath.render = savedRender; window.savedNode = document.querySelector('#message').firstChild; true")
        coordinator.update(text: latest, fontSize: 17, textColor: .black)
        try await Task.sleep(for: .milliseconds(100))
        let reusedDOM = try await web.evaluateJavaScript("savedNode === document.querySelector('#message').firstChild && getComputedStyle(document.body).fontSize === '17px'") as? Bool
        try check(reusedDOM == true, "Changing text size must reuse the parsed reply")

        stage("checking detached view reuse and independent windows")
        window.contentView = nil
        coordinator.recycle()
        let previousDeliveries = deliveries.count
        var warmReady: String?
        var warmEvents: [String?] = []
        let warm = MathMessageCoordinator.acquire(text: latest, onReady: {
            warmReady = $0; warmEvents.append($0)
        }, onHeight: { height = $0 })
        let warmWeb = warm.makeWebView()
        try check(warmWeb === web, "Reopening a recent reply must reuse its loaded view")
        let other = MathMessageCoordinator.acquire(text: latest, onReady: { _ in }, onHeight: { _ in })
        try check(other !== warm, "Active windows must never share a renderer")
        other.dispose()
        window.contentView = warmWeb
        let warmStart = Date()
        warm.update(text: latest, fontSize: 17, textColor: .black)
        try await waitFor("reopened reply") { warmReady == latest }
        let warmDuration = Date().timeIntervalSince(warmStart)
        try check(deliveries.count == previousDeliveries, "Reusing a view must disconnect its old presentation callbacks")
        let keptDOM = try await warmWeb.evaluateJavaScript("savedNode === document.querySelector('#message').firstChild") as? Bool
        try check(keptDOM == true, "Reopening must preserve the already rendered formulas")

        stage("checking WebKit process recovery")
        warmEvents.removeAll()
        warm.webViewWebContentProcessDidTerminate(warmWeb)
        // Observe transitions even when a local reload finishes between polls.
        try await waitFor("native fallback after termination") { warmEvents.contains(where: { $0 == nil }) }
        try await waitFor("recovered reply") { warmReady == latest }
        let recoveredText = try await warmWeb.evaluateJavaScript("document.querySelector('#message').textContent") as? String ?? ""
        try check(recoveredText.contains("Latest reply"), "Recovery must restore the current content")

        stage("checking a stalled JavaScript completion")
        _ = try await warmWeb.evaluateJavaScript("MarginMath.render = () => new Promise(() => {}); true")
        let afterStall = "Saved text remains available during a renderer timeout."
        warm.update(text: afterStall, fontSize: 17, textColor: .black)
        try await waitFor("native fallback during timeout") { warmReady == nil }
        try await waitFor("automatic timeout recovery") { warmReady == afterStall }
        window.contentView = nil
        warm.recycle()
        warm.webViewWebContentProcessDidTerminate(warmWeb)
        let replacement = MathMessageCoordinator.acquire(text: afterStall, onReady: { _ in }, onHeight: { _ in })
        try check(replacement !== warm, "A terminated idle process must be removed from the cache")
        replacement.dispose()

        stage("checking unavailable renderer resources")
        var missingReady: String?
        let missing = MathMessageCoordinator(resources: Bundle.main.bundleURL.appendingPathComponent("missing-renderer"),
                                             timeoutInterval: 0.1, onReady: { missingReady = $0 }, onHeight: { _ in })
        let missingWeb = missing.makeWebView()
        defer { missing.dispose() }
        window.contentView = missingWeb
        missing.update(text: "Still readable without WebKit resources.", fontSize: 13, textColor: .black)
        try await Task.sleep(for: .milliseconds(500))
        try check(missingReady == nil && !missingWeb.isLoading, "Permanent failure must keep the native fallback without endless reloads")
        timings = String(format: "Cold %.3fs, reused %.3fs", coldDuration, warmDuration)
    }
}
