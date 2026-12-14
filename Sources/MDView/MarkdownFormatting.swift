import AppKit
import SwiftUI

enum MarkdownFormatting: String, CaseIterable {
    case bold, italic, link

    var title: String {
        switch self {
        case .bold: "Bold"
        case .italic: "Italic"
        case .link: "Insert Link"
        }
    }

    var shortcut: KeyEquivalent {
        switch self {
        case .bold: "b"
        case .italic: "i"
        case .link: "k"
        }
    }

    @MainActor
    func apply(to editor: NSTextView) {
        guard editor.isEditable, !editor.hasMarkedText() else { return }
        let source = editor.string as NSString
        let selection = editor.selectedRange()
        let edit = self == .link
            ? linkEdit(source, selection: selection)
            : emphasisEdit(source, selection: selection)
        edit.apply(to: editor)
    }

    @MainActor
    static func applyHeading(_ level: Int?, to editor: NSTextView) {
        guard editor.isEditable, !editor.hasMarkedText() else { return }
        let source = editor.string as NSString
        let selection = editor.selectedRange()
        guard selection.length > 0 else { return }

        // A drag ending at the start of the next line leaves that line untouched.
        let lines = source.lineRange(for: NSRange(location: selection.location, length: selection.length - 1))
        let prefix = level.map { String(repeating: "#", count: $0) + " " } ?? ""
        var replacement = ""
        var firstContentOffset: Int?
        var lastContentEnd = 0
        var index = lines.location

        while index < NSMaxRange(lines) {
            var lineEnd = 0
            var contentEnd = 0
            source.getLineStart(nil, end: &lineEnd, contentsEnd: &contentEnd, for: NSRange(location: index, length: 0))
            let line = source.substring(with: NSRange(location: index, length: contentEnd - index))
            if !line.trimmingCharacters(in: .whitespaces).isEmpty {
                let content = headingContent(line)
                firstContentOffset = firstContentOffset ?? replacement.utf16.count + prefix.utf16.count
                replacement += prefix + content
                lastContentEnd = replacement.utf16.count
            } else {
                replacement += line
            }
            replacement += source.substring(with: NSRange(location: contentEnd, length: lineEnd - contentEnd))
            index = lineEnd
        }

        guard let firstContentOffset, replacement != source.substring(with: lines) else { return }
        Edit(
            range: lines,
            text: replacement,
            selection: NSRange(location: lines.location + firstContentOffset, length: lastContentEnd - firstContentOffset)
        ).apply(to: editor)
    }

    private static func headingContent(_ line: String) -> String {
        guard let marker = line.range(of: #"^ {0,3}#{1,6}(?:[ \t]+|$)"#, options: .regularExpression) else {
            return line
        }
        return line[marker.upperBound...].replacingOccurrences(of: #"[ \t]+#+[ \t]*$"#, with: "", options: .regularExpression)
    }

    private func emphasisEdit(_ source: NSString, selection: NSRange) -> Edit {
        let marker = self == .bold ? "**" : "*"
        let width = marker.count
        let chosen = source.substring(with: selection)
        let inner = chosen.trimmingCharacters(in: .whitespacesAndNewlines)
        let leading = chosen.rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted)
            .map { chosen.utf16.distance(from: chosen.utf16.startIndex, to: $0.lowerBound) }
            ?? chosen.utf16.count
        let range = NSRange(location: selection.location + leading, length: inner.utf16.count)
        let end = NSMaxRange(range)
        let left = starCount(in: source, from: range.location - 1, step: -1)
        let right = starCount(in: source, from: end, step: 1)
        let isWrapped = self == .bold
            ? left >= width && right >= width
            : left % 2 == 1 && right % 2 == 1

        if isWrapped {
            let replacement = NSRange(location: range.location - width, length: range.length + 2 * width)
            return Edit(range: replacement, text: inner,
                        selection: NSRange(location: replacement.location, length: range.length))
        }
        return Edit(range: range, text: marker + inner + marker,
                    selection: NSRange(location: range.location + width, length: range.length))
    }

    private func linkEdit(_ source: NSString, selection: NSRange) -> Edit {
        let label = source.substring(with: selection)
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "[", with: "\\[")
            .replacingOccurrences(of: "]", with: "\\]")
        let url = "https://"
        let nextSelection = label.isEmpty
            ? NSRange(location: selection.location + 1, length: 0)
            : NSRange(location: selection.location + label.utf16.count + 3, length: url.utf16.count)
        return Edit(range: selection, text: "[\(label)](\(url))", selection: nextSelection)
    }

    private func starCount(in source: NSString, from start: Int, step: Int) -> Int {
        var index = start
        var count = 0
        while index >= 0 && index < source.length && source.character(at: index) == 42 {
            count += 1
            index += step
        }
        return count
    }

    enum Extra: String, CaseIterable {
        case strikethrough
        case inlineCode
        case quote
        case bulletList
        case numberedList
        case taskList
        case codeBlock

        var title: String {
            switch self {
            case .strikethrough: "Strikethrough"
            case .inlineCode: "Inline Code"
            case .quote: "Quote"
            case .bulletList: "Bullet List"
            case .numberedList: "Numbered List"
            case .taskList: "Task List"
            case .codeBlock: "Code Block"
            }
        }

        var symbol: String {
            switch self {
            case .strikethrough: "strikethrough"
            case .inlineCode: "chevron.left.forwardslash.chevron.right"
            case .quote: "text.quote"
            case .bulletList: "list.bullet"
            case .numberedList: "list.number"
            case .taskList: "checklist"
            case .codeBlock: "curlybraces"
            }
        }

        @MainActor
        func apply(to editor: NSTextView) {
            guard editor.isEditable, !editor.hasMarkedText() else { return }
            let source = editor.string as NSString
            let selection = editor.selectedRange()
            let edit: Edit? = switch self {
            case .strikethrough:
                MarkdownFormatting.wrappedEdit(source, selection: selection, marker: "~~")
            case .inlineCode:
                MarkdownFormatting.inlineCodeEdit(source, selection: selection)
            case .quote, .bulletList, .numberedList, .taskList:
                MarkdownFormatting.lineFormatEdit(source, selection: selection, kind: self)
            case .codeBlock:
                MarkdownFormatting.codeBlockEdit(source, selection: selection)
            }
            edit?.apply(to: editor)
        }
    }

    private static func wrappedEdit(_ source: NSString, selection: NSRange, marker: String) -> Edit {
        let width = marker.utf16.count
        let chosen = source.substring(with: selection)
        let inner = chosen.trimmingCharacters(in: .whitespacesAndNewlines)
        let leading = chosen.rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted)
            .map { chosen.utf16.distance(from: chosen.utf16.startIndex, to: $0.lowerBound) }
            ?? chosen.utf16.count
        let range = NSRange(location: selection.location + leading, length: inner.utf16.count)
        let end = NSMaxRange(range)
        let hasLeft = range.location >= width
            && source.substring(with: NSRange(location: range.location - width, length: width)) == marker
        let hasRight = end + width <= source.length
            && source.substring(with: NSRange(location: end, length: width)) == marker

        if hasLeft && hasRight {
            let replacement = NSRange(location: range.location - width, length: range.length + 2 * width)
            return Edit(range: replacement, text: inner,
                        selection: NSRange(location: replacement.location, length: range.length))
        }
        return Edit(range: range, text: marker + inner + marker,
                    selection: NSRange(location: range.location + width, length: range.length))
    }

    private static func inlineCodeEdit(_ source: NSString, selection: NSRange) -> Edit {
        let chosen = source.substring(with: selection)
        let inner = chosen.trimmingCharacters(in: .whitespacesAndNewlines)
        let leading = chosen.rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted)
            .map { chosen.utf16.distance(from: chosen.utf16.startIndex, to: $0.lowerBound) }
            ?? chosen.utf16.count
        let range = NSRange(location: selection.location + leading, length: inner.utf16.count)
        let end = NSMaxRange(range)

        let leftTicks = backtickCount(in: source, from: range.location - 1, step: -1)
        let rightTicks = backtickCount(in: source, from: end, step: 1)
        if leftTicks > 0 && leftTicks == rightTicks {
            let replacement = NSRange(location: range.location - leftTicks, length: range.length + 2 * leftTicks)
            return Edit(range: replacement, text: inner,
                        selection: NSRange(location: replacement.location, length: range.length))
        }

        let marker = String(repeating: "`", count: longestBacktickRun(in: inner) + 1)
        let needsPadding = inner.hasPrefix("`") || inner.hasSuffix("`")
        let padded = needsPadding ? " \(inner) " : inner
        let selectionOffset = marker.utf16.count + (needsPadding ? 1 : 0)
        return Edit(
            range: range,
            text: marker + padded + marker,
            selection: NSRange(location: range.location + selectionOffset, length: range.length)
        )
    }

    private static func backtickCount(in source: NSString, from start: Int, step: Int) -> Int {
        var index = start
        var count = 0
        while index >= 0 && index < source.length && source.character(at: index) == 96 {
            count += 1
            index += step
        }
        return count
    }

    private static func longestBacktickRun(in text: String) -> Int {
        var longest = 0
        var current = 0
        for scalar in text.unicodeScalars {
            if scalar == "`" {
                current += 1
                if current > longest { longest = current }
            } else {
                current = 0
            }
        }
        return longest
    }

    private static func lineFormatEdit(_ source: NSString, selection: NSRange, kind: Extra) -> Edit? {
        let target = selection.length > 0
            ? NSRange(location: selection.location, length: selection.length - 1)
            : selection
        let lines = source.lineRange(for: target)

        struct LineSlice {
            let content: String
            let newline: String
            let isBlank: Bool
        }

        var slices: [LineSlice] = []
        var index = lines.location
        while index < NSMaxRange(lines) {
            var lineEnd = 0
            var contentEnd = 0
            source.getLineStart(nil, end: &lineEnd, contentsEnd: &contentEnd, for: NSRange(location: index, length: 0))
            let content = source.substring(with: NSRange(location: index, length: contentEnd - index))
            let newline = source.substring(with: NSRange(location: contentEnd, length: lineEnd - contentEnd))
            slices.append(LineSlice(
                content: content,
                newline: newline,
                isBlank: content.trimmingCharacters(in: .whitespaces).isEmpty
            ))
            index = lineEnd
        }

        let nonBlank = slices.filter { !$0.isBlank }
        guard !nonBlank.isEmpty else { return nil }

        let pattern: String = switch kind {
        case .quote: #"^ {0,3}> ?"#
        case .bulletList: #"^ {0,3}[-*+][ \t]+(?!\[[ xX]\][ \t]+)"#
        case .numberedList: #"^ {0,3}\d+\.[ \t]+"#
        case .taskList: #"^ {0,3}[-*+][ \t]+\[[ xX]\][ \t]+"#
        default: ""
        }
        let anyListPattern = #"^ {0,3}(?:[-*+][ \t]+(?:\[[ xX]\][ \t]+)?|\d+\.[ \t]+)"#
        let allMatch = nonBlank.allSatisfy { $0.content.range(of: pattern, options: .regularExpression) != nil }

        var replacement = ""
        var firstContentOffset: Int?
        var lastContentEnd = 0
        var itemNumber = 1

        for slice in slices {
            if slice.isBlank {
                replacement += slice.content + slice.newline
                continue
            }

            let updated: String
            let prefixLength: Int
            if allMatch {
                updated = slice.content.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
                prefixLength = 0
            } else if kind == .quote && slice.content.range(of: pattern, options: .regularExpression) != nil {
                updated = slice.content
                prefixLength = 0
            } else {
                let prefix: String
                switch kind {
                case .quote: prefix = "> "
                case .bulletList: prefix = "- "
                case .numberedList:
                    prefix = "\(itemNumber). "
                    itemNumber += 1
                case .taskList: prefix = "- [ ] "
                default: prefix = ""
                }
                let body = kind == .quote
                    ? slice.content
                    : slice.content.replacingOccurrences(of: anyListPattern, with: "", options: .regularExpression)
                updated = prefix + body
                prefixLength = prefix.utf16.count
            }

            firstContentOffset = firstContentOffset ?? replacement.utf16.count + prefixLength
            replacement += updated
            lastContentEnd = replacement.utf16.count
            replacement += slice.newline
        }

        guard let firstContentOffset, replacement != source.substring(with: lines) else { return nil }
        return Edit(
            range: lines,
            text: replacement,
            selection: NSRange(location: lines.location + firstContentOffset, length: lastContentEnd - firstContentOffset)
        )
    }

    private static func codeBlockEdit(_ source: NSString, selection: NSRange) -> Edit {
        let target = selection.length > 0
            ? NSRange(location: selection.location, length: selection.length - 1)
            : selection
        let lines = source.lineRange(for: target)
        let block = source.substring(with: lines)

        let trailingNewline: String
        let body: String
        if block.hasSuffix("\r\n") {
            trailingNewline = "\r\n"
            body = String(block.dropLast(1))
        } else if block.hasSuffix("\n") {
            trailingNewline = "\n"
            body = String(block.dropLast(1))
        } else {
            trailingNewline = ""
            body = block
        }

        let newline = (trailingNewline == "\r\n" || body.contains("\r\n")) ? "\r\n" : "\n"
        let bodyLines = body.components(separatedBy: newline)
        let openFenceCount = bodyLines.first.flatMap { line -> Int? in
            guard let range = line.range(of: #"^ {0,3}(`{3,})"#, options: .regularExpression) else { return nil }
            return line[range].filter { $0 == "`" }.count
        }
        let closeFenceCount = bodyLines.last.flatMap { line -> Int? in
            guard let range = line.range(of: #"^ {0,3}(`{3,})[ \t]*$"#, options: .regularExpression) else { return nil }
            return line[range].filter { $0 == "`" }.count
        }
        let isFenced = bodyLines.count >= 2
            && openFenceCount != nil
            && closeFenceCount != nil
            && (closeFenceCount ?? 0) >= (openFenceCount ?? 0)

        if isFenced {
            let unwrapped = bodyLines.dropFirst().dropLast().joined(separator: newline)
            return Edit(
                range: lines,
                text: unwrapped + trailingNewline,
                selection: NSRange(location: lines.location, length: unwrapped.utf16.count)
            )
        }

        let fence = String(repeating: "`", count: max(3, longestBacktickRun(in: body) + 1))
        let openFence = "\(fence)\(newline)"
        let wrapped = "\(openFence)\(body)\(newline)\(fence)\(trailingNewline)"
        return Edit(
            range: lines,
            text: wrapped,
            selection: NSRange(location: lines.location + openFence.utf16.count, length: body.utf16.count)
        )
    }

    struct Edit {
        let range: NSRange
        let text: String
        let selection: NSRange

        @MainActor
        func apply(to editor: NSTextView) {
            editor.breakUndoCoalescing()
            editor.insertText(text, replacementRange: range)
            editor.setSelectedRange(selection)
            editor.scrollRangeToVisible(selection)
            editor.breakUndoCoalescing()
        }
    }
}

struct MarkdownFormattingCommands: Commands {
    var body: some Commands {
        CommandMenu("Format") {
            ForEach(MarkdownFormatting.allCases, id: \.self) { formatting in
                Button(formatting.title) {
                    guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView,
                          editor.identifier == MarkdownSourceEditor.identifier else { return }
                    formatting.apply(to: editor)
                }
                .keyboardShortcut(formatting.shortcut, modifiers: .command)
            }
        }
    }
}

@MainActor
final class MarkdownSelection: ObservableObject {
    @Published private(set) var hasSelection = false
    @Published private(set) var anchorRect: CGRect?
    weak var editor: NSTextView?
    weak var scrollView: NSScrollView?
    var suppressedRange: NSRange?

    func hide() {
        if hasSelection { hasSelection = false }
        if anchorRect != nil { anchorRect = nil }
    }

    func refresh() {
        if (NSEvent.pressedMouseButtons & 1) != 0 {
            hide()
            return
        }

        guard let editor, let scrollView, let window = editor.window else {
            suppressedRange = nil
            hide()
            return
        }

        let range = editor.selectedRange()
        guard range.length > 0 else {
            suppressedRange = nil
            hide()
            return
        }

        if let suppressedRange {
            if range == suppressedRange {
                hide()
                return
            }
            self.suppressedRange = nil
        }

        let rect = selectionAnchorRect(in: editor, scrollView: scrollView, window: window, range: range)
        if hasSelection != (rect != nil) { hasSelection = (rect != nil) }
        if anchorRect != rect { anchorRect = rect }
    }

    private func selectionAnchorRect(
        in editor: NSTextView,
        scrollView: NSScrollView,
        window: NSWindow,
        range: NSRange
    ) -> CGRect? {
        let source = editor.string as NSString
        guard source.length > 0 else { return nil }

        // Trim a single trailing newline so a drag ending at the start of the next line anchors on the last selected line.
        var lastIndex = min(NSMaxRange(range) - 1, source.length - 1)
        if range.length > 1 {
            let ch = source.character(at: lastIndex)
            if ch == 10 || ch == 13 {
                lastIndex -= 1
                if lastIndex > range.location && ch == 10 && source.character(at: lastIndex) == 13 {
                    lastIndex -= 1
                }
            }
        }
        guard lastIndex >= range.location else { return nil }

        let visibleRect = CGRect(origin: .zero, size: scrollView.bounds.size)
        guard visibleRect.width > 0, visibleRect.height > 0 else { return nil }

        // Walk backwards by line from lastIndex to find the last visible selected line.
        var probe = lastIndex
        while probe >= range.location {
            let lineRange = source.lineRange(for: NSRange(location: probe, length: 0))
            let segStart = max(range.location, lineRange.location)
            let segEnd = min(lastIndex, max(segStart, NSMaxRange(lineRange) - 1))

            if let rect = segmentRect(from: segStart, to: segEnd, in: editor, scrollView: scrollView, window: window),
               rect.intersects(visibleRect) {
                return rect
            }

            if lineRange.location <= range.location || lineRange.location == 0 {
                break
            }
            probe = lineRange.location - 1
        }
        return nil
    }

    private func segmentRect(
        from start: Int,
        to end: Int,
        in editor: NSTextView,
        scrollView: NSScrollView,
        window: NSWindow
    ) -> CGRect? {
        let startScreen = editor.firstRect(forCharacterRange: NSRange(location: start, length: 1), actualRange: nil)
        let endScreen = start == end
            ? startScreen
            : editor.firstRect(forCharacterRange: NSRange(location: end, length: 1), actualRange: nil)
        guard !endScreen.isNull, endScreen.height > 0 else { return nil }

        let sameVisualLine = !startScreen.isNull
            && abs(startScreen.minY - endScreen.minY) < endScreen.height * 0.5
        let anchorScreen = sameVisualLine ? startScreen.union(endScreen) : endScreen

        let windowRect = window.convertFromScreen(anchorScreen)
        let scrollRect = scrollView.convert(windowRect, from: nil)
        if scrollView.isFlipped {
            return scrollRect
        }
        return CGRect(
            x: scrollRect.minX,
            y: scrollView.bounds.height - scrollRect.maxY,
            width: scrollRect.width,
            height: scrollRect.height
        )
    }
}

private struct ToolbarSizePreferenceKey: PreferenceKey {
    static var defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}

struct FloatingSelectionOverlay: View {
    @ObservedObject var selection: MarkdownSelection
    private var toolbarSizeState = SwiftUI.State<CGSize>(wrappedValue: CGSize(width: 220, height: 34))

    var body: some View {
        GeometryReader { geometry in
            if selection.hasSelection, let anchor = selection.anchorRect {
                let pos = resolvedPosition(anchor: anchor, in: geometry.size)
                floatingCapsule
                    .background(
                        GeometryReader { proxy in
                            Color.clear.preference(key: ToolbarSizePreferenceKey.self, value: proxy.size)
                        }
                    )
                    .onPreferenceChange(ToolbarSizePreferenceKey.self) { size in
                        if size != .zero { toolbarSizeState.wrappedValue = size }
                    }
                    .position(x: pos.x, y: pos.y)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(.easeOut(duration: 0.14), value: selection.hasSelection)
    }

    @ViewBuilder
    private var floatingCapsule: some View {
        let content = MarkdownSelectionTools(selection: selection)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)

        if #available(macOS 26.0, *) {
            content
                .glassEffect(.regular, in: Capsule())
                .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
        } else {
            content
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(.primary.opacity(0.12), lineWidth: 0.75))
                .shadow(color: .black.opacity(0.16), radius: 12, y: 4)
        }
    }

    private func resolvedPosition(anchor: CGRect, in container: CGSize) -> CGPoint {
        let toolbarSize = toolbarSizeState.wrappedValue
        let margin: CGFloat = 10
        let gap: CGFloat = 8
        let halfW = toolbarSize.width / 2
        let halfH = toolbarSize.height / 2

        let minX = halfW + margin
        let maxX = max(minX, container.width - halfW - margin)
        let x = min(max(anchor.midX, minX), maxX)

        let belowCenterY = anchor.maxY + gap + halfH
        let overflowsBelow = belowCenterY + halfH + margin > container.height
        let aboveCenterY = anchor.minY - gap - halfH
        let fitsAbove = aboveCenterY - halfH - margin >= 0

        let rawY = (overflowsBelow && fitsAbove) ? aboveCenterY : belowCenterY
        let minY = halfH + margin
        let maxY = max(minY, container.height - halfH - margin)
        let y = min(max(rawY, minY), maxY)
        return CGPoint(x: x, y: y)
    }
}

struct MarkdownSelectionTools: View {
    let selection: MarkdownSelection

    var body: some View {
        HStack(spacing: 6) {
            Menu {
                Button("Body") { setHeading(nil) }
                Divider()
                ForEach(1...6, id: \.self) { level in
                    Button("H\(level)") { setHeading(level) }
                }
            } label: {
                Label("Heading", systemImage: "textformat.size")
            }
            .menuStyle(.borderlessButton)
            .labelStyle(.titleAndIcon)
            .fixedSize()

            Divider()
                .frame(height: 14)

            formatButton(.bold, symbol: "bold")
            formatButton(.italic, symbol: "italic")
            formatButton(.link, symbol: "link")

            Menu {
                extraButton(.strikethrough)
                extraButton(.inlineCode)
                Divider()
                extraButton(.quote)
                extraButton(.bulletList)
                extraButton(.numberedList)
                extraButton(.taskList)
                Divider()
                extraButton(.codeBlock)
            } label: {
                Label("More Markdown", systemImage: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("More Markdown")
        }
        .buttonStyle(.borderless)
        .controlSize(.small)
        .labelStyle(.iconOnly)
    }

    private func setHeading(_ level: Int?) {
        guard let editor = selection.editor else { return }
        editor.window?.makeFirstResponder(editor)
        MarkdownFormatting.applyHeading(level, to: editor)
    }

    private func formatButton(_ formatting: MarkdownFormatting, symbol: String) -> some View {
        Button {
            guard let editor = selection.editor else { return }
            editor.window?.makeFirstResponder(editor)
            formatting.apply(to: editor)
        } label: {
            Label(formatting.title, systemImage: symbol)
        }
        .help(formatting.title)
    }

    private func extraButton(_ formatting: MarkdownFormatting.Extra) -> some View {
        Button {
            guard let editor = selection.editor else { return }
            editor.window?.makeFirstResponder(editor)
            formatting.apply(to: editor)
        } label: {
            Label(formatting.title, systemImage: formatting.symbol)
        }
    }
}
