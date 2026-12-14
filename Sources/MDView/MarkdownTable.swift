import AppKit

enum MarkdownTable {
    @MainActor
    static func insert(columns: Int, bodyRows: Int, in editor: NSTextView) {
        guard (1...12).contains(columns), (1...40).contains(bodyRows),
              editor.isEditable, !editor.hasMarkedText() else { return }

        let source = editor.string as NSString
        let placement = MarkdownBlockPlacement(after: editor.selectedRange(), in: source)
        let header = row((1...columns).map { "Column \($0)" })
        let separator = row(Array(repeating: "---", count: columns))
        let body = Array(repeating: row(Array(repeating: "", count: columns)), count: bodyRows)
        let table = ([header, separator] + body).joined(separator: placement.newline)
        placement.edit(text: table, selectionOffset: 2, selectionLength: "Column 1".utf16.count).apply(to: editor)
    }

    @MainActor
    static func navigate(backwards: Bool, in editor: NSTextView) -> Bool {
        guard editor.isEditable, !editor.hasMarkedText() else { return false }
        let source = editor.string as NSString
        let selection = editor.selectedRange()
        let current = tableRow(at: selection.location, in: source)
        guard !current.cells.isEmpty else { return false }

        var first = current
        while first.start > 0 {
            let previous = tableRow(at: first.start - 1, in: source)
            guard !previous.cells.isEmpty else { break }
            first = previous
        }
        let separator = tableRow(at: first.end, in: source)
        guard separator.start != first.start, separator.cells.count == first.cells.count,
              separator.cells.allSatisfy({
                  source.substring(with: $0).range(of: #"^:?-{3,}:?$"#, options: .regularExpression) != nil
              }),
              current.start != separator.start else { return false }

        let column = current.cells.lastIndex(where: { $0.location <= selection.location }) ?? 0
        if backwards {
            if column > 0 {
                select(current.cells[column - 1], in: editor)
            } else {
                guard current.start > first.start else { return false }
                let previous = tableRow(at: current.start - 1, in: source)
                let target = previous.start == separator.start ? first : previous
                guard let cell = target.cells.last else { return false }
                select(cell, in: editor)
            }
            return true
        }

        if column + 1 < current.cells.count {
            select(current.cells[column + 1], in: editor)
            return true
        }

        let nextStart = current.start == first.start ? separator.end : current.end
        let next = tableRow(at: nextStart, in: source)
        if next.start > separator.start, let cell = next.cells.first {
            select(cell, in: editor)
        } else {
            let last = current.start == first.start ? separator : current
            let newline = MarkdownBlockPlacement.lineEnding(in: source, contentEnd: last.contentEnd, lineEnd: last.end)
            let newRow = newline + row(Array(repeating: "", count: first.cells.count))
            MarkdownFormatting.Edit(
                range: NSRange(location: last.contentEnd, length: 0),
                text: newRow,
                selection: NSRange(location: last.contentEnd + newline.utf16.count + 2, length: 0)
            ).apply(to: editor)
        }
        return true
    }

    private struct TableRow {
        let start: Int
        let contentEnd: Int
        let end: Int
        let cells: [NSRange]
    }

    private static func tableRow(at location: Int, in source: NSString) -> TableRow {
        var start = 0
        var end = 0
        var contentEnd = 0
        source.getLineStart(&start, end: &end, contentsEnd: &contentEnd,
                            for: NSRange(location: location, length: 0))
        var pipes: [Int] = []
        var escapes = 0
        for index in start..<contentEnd {
            let character = source.character(at: index)
            if character == 92 {
                escapes += 1
            } else {
                if character == 124 && escapes.isMultiple(of: 2) { pipes.append(index) }
                escapes = 0
            }
        }
        guard let first = pipes.first, let last = pipes.last, first != last,
              source.substring(with: NSRange(location: start, length: first - start))
                  .trimmingCharacters(in: .whitespaces).isEmpty,
              source.substring(with: NSRange(location: last + 1, length: contentEnd - last - 1))
                  .trimmingCharacters(in: .whitespaces).isEmpty else {
            return TableRow(start: start, contentEnd: contentEnd, end: end, cells: [])
        }
        let cells = zip(pipes, pipes.dropFirst()).map { left, right in
            var cellStart = left + 1
            while cellStart < right && [9, 32].contains(source.character(at: cellStart)) { cellStart += 1 }
            if cellStart == right {
                return NSRange(location: min(left + 2, right), length: 0)
            }

            var cellEnd = right
            while cellEnd > cellStart && [9, 32].contains(source.character(at: cellEnd - 1)) { cellEnd -= 1 }
            return NSRange(location: cellStart, length: cellEnd - cellStart)
        }
        return TableRow(start: start, contentEnd: contentEnd, end: end, cells: cells)
    }

    @MainActor
    private static func select(_ range: NSRange, in editor: NSTextView) {
        editor.setSelectedRange(range)
        editor.scrollRangeToVisible(range)
    }

    private static func row(_ cells: [String]) -> String {
        "| " + cells.joined(separator: " | ") + " |"
    }

}
