import AppKit

enum MarkdownInsertion {
    enum Item: String, CaseIterable {
        case bulletList, numberedList, taskList, quote, codeBlock, link, divider, mathBlock
    }

    @MainActor
    static func applyHeading(_ level: Int, in editor: NSTextView) {
        guard (1...6).contains(level), editor.isEditable, !editor.hasMarkedText() else { return }
        guard let line = insertionLine(in: editor) else {
            MarkdownFormatting.applyHeading(level, to: editor)
            return
        }
        let text = (editor.string as NSString).substring(with: line)
        let marker = String(repeating: "#", count: level) + " "
        if text.trimmingCharacters(in: .whitespaces).isEmpty {
            insertMarker(marker, replacing: line, in: editor)
        } else {
            formatCurrentLine(line, in: editor) {
                editor.setSelectedRange(line)
                MarkdownFormatting.applyHeading(level, to: editor)
            }
        }
    }

    @MainActor
    static func apply(_ item: Item, in editor: NSTextView) {
        guard editor.isEditable, !editor.hasMarkedText() else { return }
        switch item {
        case .bulletList: applyLineFormat(.bulletList, marker: "- ", in: editor)
        case .numberedList: applyLineFormat(.numberedList, marker: "1. ", in: editor)
        case .taskList: applyLineFormat(.taskList, marker: "- [ ] ", in: editor)
        case .quote: applyLineFormat(.quote, marker: "> ", in: editor)
        case .link: MarkdownFormatting.link.apply(to: editor)
        case .divider: insertBlock("---", in: editor)
        case .mathBlock: insertBlock("$$", closingFence: "$$", canWrapSelection: true, in: editor)
        case .codeBlock:
            if editor.selectedRange().length > 0 {
                MarkdownFormatting.Extra.codeBlock.apply(to: editor)
            } else {
                insertBlock("```", closingFence: "```", in: editor)
            }
        }
    }

    @MainActor
    private static func applyLineFormat(_ format: MarkdownFormatting.Extra, marker: String, in editor: NSTextView) {
        guard let line = insertionLine(in: editor) else {
            format.apply(to: editor)
            return
        }
        let contents = (editor.string as NSString).substring(with: line)
        if contents.trimmingCharacters(in: .whitespaces).isEmpty {
            insertMarker(marker, replacing: line, in: editor)
        } else {
            formatCurrentLine(line, in: editor) { format.apply(to: editor) }
        }
    }

    @MainActor
    private static func insertionLine(in editor: NSTextView) -> NSRange? {
        let selection = editor.selectedRange()
        guard selection.length == 0 else { return nil }
        let source = editor.string as NSString
        var start = 0
        var contentEnd = 0
        source.getLineStart(&start, end: nil, contentsEnd: &contentEnd, for: selection)
        return NSRange(location: start, length: contentEnd - start)
    }

    @MainActor
    private static func insertMarker(_ marker: String, replacing line: NSRange, in editor: NSTextView) {
        MarkdownFormatting.Edit(
            range: line, text: marker,
            selection: NSRange(location: line.location + marker.utf16.count, length: 0)
        ).apply(to: editor)
    }

    @MainActor
    private static func formatCurrentLine(_ line: NSRange, in editor: NSTextView, apply: () -> Void) {
        let caret = editor.selectedRange().location
        let length = editor.string.utf16.count
        apply()
        let textChange = editor.string.utf16.count - length
        let newCaret = min(max(line.location, caret + textChange), NSMaxRange(line) + textChange)
        editor.setSelectedRange(NSRange(location: newCaret, length: 0))
        editor.scrollRangeToVisible(editor.selectedRange())
    }

    @MainActor
    private static func insertBlock(_ opening: String, closingFence: String? = nil,
                                    canWrapSelection: Bool = false, in editor: NSTextView) {
        let source = editor.string as NSString
        let selection = editor.selectedRange()
        let wraps = canWrapSelection && selection.length > 0
        let placement = wraps
            ? MarkdownBlockPlacement(replacing: selection, in: source)
            : MarkdownBlockPlacement(after: selection, in: source)
        if let closingFence {
            let contents = wraps ? source.substring(with: selection).trimmingCharacters(in: .whitespacesAndNewlines) : ""
            let openingLine = opening + placement.newline
            let fenced = openingLine + contents + placement.newline + closingFence
            placement.edit(text: fenced, selectionOffset: openingLine.utf16.count, selectionLength: contents.utf16.count)
                .apply(to: editor)
        } else {
            placement.edit(text: opening, selectionOffset: opening.utf16.count + placement.newline.utf16.count).apply(to: editor)
        }
    }
}

struct MarkdownBlockPlacement {
    let newline: String
    private let range: NSRange
    private let before: String
    private let after: String

    init(after selection: NSRange, in source: NSString) {
        let last = selection.length > 0 ? NSMaxRange(selection) - 1 : selection.location
        var lineStart = 0
        var lineEnd = 0
        var contentEnd = 0
        source.getLineStart(&lineStart, end: &lineEnd, contentsEnd: &contentEnd,
                            for: NSRange(location: last, length: 0))
        let line = source.substring(with: NSRange(location: lineStart, length: contentEnd - lineStart))
        let insertion = line.trimmingCharacters(in: .whitespaces).isEmpty ? lineStart : contentEnd
        self.init(range: NSRange(location: insertion, length: 0),
                  newline: Self.lineEnding(in: source, contentEnd: contentEnd, lineEnd: lineEnd), source: source)
    }

    init(replacing range: NSRange, in source: NSString) {
        var end = 0
        var contentEnd = 0
        source.getLineStart(nil, end: &end, contentsEnd: &contentEnd, for: range)
        self.init(range: range, newline: Self.lineEnding(in: source, contentEnd: contentEnd, lineEnd: end), source: source)
    }

    private init(range: NSRange, newline: String, source: NSString) {
        self.range = range
        self.newline = newline
        before = range.location == 0 ? "" : String(repeating: newline, count:
            2 - Self.adjacentNewlines(in: source, from: range.location, direction: -1))
        let end = NSMaxRange(range)
        after = end == source.length ? newline : String(repeating: newline, count:
            2 - Self.adjacentNewlines(in: source, from: end, direction: 1))
    }

    func edit(text: String, selectionOffset: Int, selectionLength: Int = 0) -> MarkdownFormatting.Edit {
        MarkdownFormatting.Edit(
            range: range, text: before + text + after,
            selection: NSRange(location: range.location + before.utf16.count + selectionOffset, length: selectionLength)
        )
    }

    static func lineEnding(in source: NSString, contentEnd: Int, lineEnd: Int) -> String {
        if lineEnd > contentEnd {
            return source.substring(with: NSRange(location: contentEnd, length: lineEnd - contentEnd))
        }
        let first = source.rangeOfCharacter(from: .newlines)
        if first.location == NSNotFound { return "\n" }
        if source.character(at: first.location) == 13 && first.location + 1 < source.length
            && source.character(at: first.location + 1) == 10 { return "\r\n" }
        return source.substring(with: first)
    }

    private static func adjacentNewlines(in source: NSString, from boundary: Int, direction: Int) -> Int {
        var index = direction < 0 ? boundary - 1 : boundary
        var count = 0
        while count < 2 && index >= 0 && index < source.length {
            let character = source.character(at: index)
            guard character == 10 || character == 13 else { break }
            index += direction
            if ((direction > 0 && character == 13) || (direction < 0 && character == 10)),
               index >= 0 && index < source.length,
               source.character(at: index) == (character == 13 ? 10 : 13) {
                index += direction
            }
            count += 1
        }
        return count
    }
}
