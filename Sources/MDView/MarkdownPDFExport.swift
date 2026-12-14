import AppKit
import UniformTypeIdentifiers
import WebKit

@MainActor
final class MarkdownPDFExport: NSObject, WKNavigationDelegate {
    private let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 595, height: 842))
    private var loading: CheckedContinuation<Void, Error>?
    private var printing: CheckedContinuation<Bool, Never>?

    static func present(markdown: String, filename: String, window: NSWindow?) {
        let panel = NSSavePanel()
        panel.title = "Export PDF"
        panel.prompt = "Export"
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = (filename.isEmpty ? "Untitled" : filename) + ".pdf"
        let save: (NSApplication.ModalResponse) -> Void = { [weak window] response in
            guard response == .OK, let destination = panel.url else { return }
            Task { @MainActor [weak window] in
                do {
                    try await MarkdownPDFExport().write(markdown: markdown, to: destination)
                } catch {
                    let alert = NSAlert(error: error)
                    if let window, window.isVisible {
                        alert.beginSheetModal(for: window, completionHandler: nil)
                    } else {
                        alert.runModal()
                    }
                }
            }
        }
        if let window {
            panel.beginSheetModal(for: window, completionHandler: save)
        } else {
            panel.begin(completionHandler: save)
        }
    }

    func write(markdown: String, to destination: URL) async throws {
        guard let page = Bundle.module.url(forResource: "index", withExtension: "html", subdirectory: "Preview") else {
            throw CocoaError(.fileNoSuchFile)
        }
        try await write(markdown: markdown, to: destination, using: page)
    }

    func write(markdown: String, to destination: URL, using page: URL) async throws {
        webView.navigationDelegate = self
        try await withCheckedThrowingContinuation { continuation in
            loading = continuation
            webView.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
        }
        _ = try await webView.callAsyncJavaScript(
            "return await window.renderForPDF(markdown)",
            arguments: ["markdown": markdown],
            in: nil,
            contentWorld: .page
        )

        let printInfo = NSPrintInfo()
        printInfo.paperSize = NSSize(width: 595.28, height: 841.89)
        printInfo.topMargin = 44
        printInfo.bottomMargin = 44
        printInfo.leftMargin = 48
        printInfo.rightMargin = 48
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .automatic
        printInfo.isHorizontallyCentered = false
        printInfo.isVerticallyCentered = false

        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
        defer { try? FileManager.default.removeItem(at: temporary) }
        printInfo.jobDisposition = .save
        printInfo.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = temporary
        let operation = webView.printOperation(with: printInfo)
        // WebKit supplies page counts to the separate printing thread.
        operation.view?.frame = webView.bounds
        operation.canSpawnSeparateThread = true
        operation.jobTitle = destination.deletingPathExtension().lastPathComponent
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        let hostWindow = NSWindow(
            contentRect: webView.bounds,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        hostWindow.contentView = webView
        let succeeded = await withCheckedContinuation { continuation in
            printing = continuation
            operation.runModal(
                for: hostWindow,
                delegate: self,
                didRun: #selector(printingDidComplete(_:success:contextInfo:)),
                contextInfo: nil
            )
        }
        hostWindow.contentView = nil
        guard succeeded else { throw CocoaError(.fileWriteUnknown) }
        try Data(contentsOf: temporary).write(to: destination, options: .atomic)
    }

    @objc private func printingDidComplete(_ operation: NSPrintOperation, success: Bool, contextInfo: UnsafeMutableRawPointer?) {
        let continuation = printing
        printing = nil
        continuation?.resume(returning: success)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        finishLoading(.success(()))
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finishLoading(.failure(error))
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finishLoading(.failure(error))
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        finishLoading(.failure(CocoaError(.fileReadUnknown)))
    }

    private func finishLoading(_ result: Result<Void, Error>) {
        let continuation = loading
        loading = nil
        continuation?.resume(with: result)
    }
}
