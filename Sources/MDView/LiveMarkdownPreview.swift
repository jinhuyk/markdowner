import SwiftUI
import WebKit

struct LiveMarkdownPreview: NSViewRepresentable {
    let markdown: String
    let zoom: Double
    let onRevealSource: (Range<Int>) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.add(context.coordinator, name: "revealSource")
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator

        if let page = Bundle.module.url(forResource: "index", withExtension: "html", subdirectory: "Preview") {
            webView.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
        }
        return webView
    }

    static func dismantleNSView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "revealSource")
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        if webView.pageZoom != zoom { webView.pageZoom = zoom }
        context.coordinator.onRevealSource = onRevealSource
        context.coordinator.update(markdown: markdown, in: webView)
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var onRevealSource: ((Range<Int>) -> Void)?
        private var revision = 0
        private var loaded = false
        private var markdown = ""

        func update(markdown: String, in webView: WKWebView) {
            guard self.markdown != markdown else { return }
            revision += 1
            self.markdown = markdown
            render(in: webView)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            loaded = true
            render(in: webView)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            loaded = false
            webView.reload()
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            let url = navigationAction.request.url
            if navigationAction.navigationType == .linkActivated,
               let url, ["https", "http", "mailto"].contains(url.scheme?.lowercased() ?? "") {
                NSWorkspace.shared.open(url)
            }
            decisionHandler(url?.isFileURL == true && navigationAction.navigationType != .linkActivated ? .allow : .cancel)
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.frameInfo.isMainFrame, let payload = message.body as? [String: Int],
                  payload["revision"] == revision, let start = payload["start"],
                  let end = payload["end"], start >= 0, end > start else { return }
            onRevealSource?(start..<end)
        }

        private func render(in webView: WKWebView) {
            guard loaded else { return }
            webView.callAsyncJavaScript(
                "window.updatePreview(markdown, revision)",
                arguments: ["markdown": markdown, "revision": revision],
                in: nil,
                in: .page,
                completionHandler: nil
            )
        }
    }
}
