import AppKit
import SwiftUI

struct SourceReveal {
    let id = UUID()
    let lines: Range<Int>

    func selection(in text: String) -> NSRange? {
        let source = text as NSString
        var starts = [0]
        var index = 0
        while starts.count <= lines.upperBound && index < source.length {
            let character = source.character(at: index)
            index += 1
            if character == 13 {
                if index < source.length && source.character(at: index) == 10 {
                    index += 1
                }
                starts.append(index)
            } else if character == 10 {
                starts.append(index)
            }
        }

        guard starts.indices.contains(lines.lowerBound) else { return nil }
        let start = starts[lines.lowerBound]
        var end = starts.indices.contains(lines.upperBound) ? starts[lines.upperBound] : source.length
        while end > start && (source.character(at: end - 1) == 10 || source.character(at: end - 1) == 13) {
            end -= 1
        }
        return NSRange(location: start, length: end - start)
    }
}

struct MarkdownSourceEditor: NSViewRepresentable {
    static let identifier = NSUserInterfaceItemIdentifier("markdown-source-editor")

    @Binding var text: String
    let reveal: SourceReveal?
    let selection: MarkdownSelection
    var zoom: Double = 1.0

    func makeCoordinator() -> Coordinator { Coordinator(text: $text, selection: selection) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        guard let editor = scrollView.documentView as? NSTextView else { return scrollView }
        editor.isRichText = false
        editor.allowsUndo = true
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticLinkDetectionEnabled = false
        editor.font = .monospacedSystemFont(ofSize: 15 * zoom, weight: .regular)
        editor.textColor = .textColor
        editor.textContainerInset = NSSize(width: 25, height: 24)
        editor.identifier = Self.identifier
        editor.setAccessibilityLabel("Markdown source")
        editor.string = text
        editor.delegate = context.coordinator
        selection.editor = editor
        selection.scrollView = scrollView
        context.coordinator.observe(scrollView: scrollView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let editor = scrollView.documentView as? NSTextView else { return }
        context.coordinator.text = $text
        let targetFontSize = CGFloat(15 * zoom)
        if let currentFont = editor.font, abs(currentFont.pointSize - targetFontSize) > 0.1 {
            editor.font = .monospacedSystemFont(ofSize: targetFontSize, weight: .regular)
            DispatchQueue.main.async { [weak selection] in selection?.refresh() }
        }
        if editor.string != text && !editor.hasMarkedText() {
            let previous = editor.selectedRange()
            editor.string = text
            let length = (text as NSString).length
            let start = min(previous.location, length)
            editor.setSelectedRange(NSRange(location: start, length: min(previous.length, length - start)))
        }

        if let reveal, context.coordinator.lastReveal != reveal.id,
           let revealRange = reveal.selection(in: editor.string) {
            context.coordinator.lastReveal = reveal.id
            selection.suppressedRange = revealRange
            selection.hide()
            editor.window?.makeFirstResponder(editor)
            editor.setSelectedRange(revealRange)
            editor.scrollRangeToVisible(NSRange(location: revealRange.location, length: 0))
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        var lastReveal: UUID?

        private let selection: MarkdownSelection
        private var observers: [NSObjectProtocol] = []
        private var mouseUpMonitor: Any?

        init(text: Binding<String>, selection: MarkdownSelection) {
            self.text = text
            self.selection = selection
        }

        deinit {
            for observer in observers {
                NotificationCenter.default.removeObserver(observer)
            }
            if let mouseUpMonitor {
                NSEvent.removeMonitor(mouseUpMonitor)
            }
        }

        func observe(scrollView: NSScrollView) {
            scrollView.contentView.postsBoundsChangedNotifications = true
            scrollView.postsFrameChangedNotifications = true

            let center = NotificationCenter.default
            observers.append(center.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: scrollView.contentView,
                queue: .main
            ) { [weak selection] _ in
                Task { @MainActor in selection?.refresh() }
            })
            observers.append(center.addObserver(
                forName: NSView.frameDidChangeNotification,
                object: scrollView,
                queue: .main
            ) { [weak selection] _ in
                Task { @MainActor in selection?.refresh() }
            })

            mouseUpMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseUp) { [weak selection] event in
                DispatchQueue.main.async {
                    selection?.refresh()
                }
                return event
            }
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            // Selection can also change while SwiftUI is updating the native view.
            DispatchQueue.main.async { [weak selection] in selection?.refresh() }
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            let backwards: Bool
            switch commandSelector {
            case #selector(NSResponder.insertTab(_:)): backwards = false
            case #selector(NSResponder.insertBacktab(_:)): backwards = true
            default: return false
            }
            guard MarkdownTable.navigate(backwards: backwards, in: textView) else { return false }
            selection.suppressedRange = textView.selectedRange()
            selection.hide()
            return true
        }

        func textDidChange(_ notification: Notification) {
            if let editor = notification.object as? NSTextView {
                text.wrappedValue = editor.string
            }
        }
    }
}
